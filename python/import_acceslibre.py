"""Load the Acceslibre CSV into the `places` table.

Normally you don't run this yourself: the `importer` service in
docker-compose.yml runs it on every `docker compose up`, with --if-empty,
so it only imports when the `places` table is still empty.

To force a re-import by hand (e.g. with a newer CSV):

    docker compose run --rm importer python scripts/import_acceslibre.py /data/acceslibre.csv

Put acceslibre.csv in the project's data/ folder: docker-compose mounts it
at /data inside the app container. Download it from
https://www.data.gouv.fr/datasets/acceslibre  (Licence Ouverte 2.0).

Safe to run again with a newer CSV: existing places are updated, not duplicated.

How it works:
  1. Create a temporary table `acceslibre_raw` with one text column per CSV column.
  2. Stream the CSV into it with COPY (Postgres's fast bulk loader).
  3. Run acceslibre_to_places.sql, which cleans the rows and fills `places`.
All three happen in one transaction: if anything fails, nothing is changed.
"""
import csv
import os
import sys
import time
from pathlib import Path

import psycopg
from psycopg import sql

TRANSFORM_SQL = Path(__file__).with_name("acceslibre_to_places.sql")


def main() -> None:
    args = sys.argv[1:]
    # --if-empty: do nothing if places already has data (used by docker compose).
    if_empty = "--if-empty" in args
    args = [a for a in args if a != "--if-empty"]
    if len(args) != 1:
        sys.exit("usage: python scripts/import_acceslibre.py /data/acceslibre.csv [--if-empty]")
    csv_path = Path(args[0])
    started = time.monotonic()

    if if_empty:
        with psycopg.connect(os.environ["DATABASE_URL"]) as conn:
            if conn.execute("SELECT EXISTS (SELECT 1 FROM places)").fetchone()[0]:
                print("places already has data: skipping import.")
                return
        if not csv_path.exists():
            # Don't crash `docker compose up` just because the CSV isn't there yet.
            print(f"WARNING: {csv_path} not found, places stays empty. "
                  "Put acceslibre.csv in the data/ folder and run `docker compose up` again.")
            return

    # Read only the first line to learn the column names.
    with csv_path.open(newline="", encoding="utf-8") as f:
        columns = next(csv.reader(f))

    with psycopg.connect(os.environ["DATABASE_URL"]) as conn:
        # 1. Staging table: same columns as the CSV, all text.
        #    TEMP = deleted automatically when we disconnect.
        conn.execute(
            sql.SQL("CREATE TEMP TABLE acceslibre_raw ({})").format(
                sql.SQL(", ").join(
                    sql.SQL("{} text").format(sql.Identifier(c)) for c in columns
                )
            )
        )

        # 2. Bulk-load the file. Postgres parses the CSV itself (quotes,
        #    commas inside quotes, line breaks inside quotes...).
        print(f"Loading {csv_path} ...")
        with conn.cursor() as cur:
            with cur.copy("COPY acceslibre_raw FROM STDIN (FORMAT csv, HEADER true)") as copy:
                with csv_path.open("rb") as f:
                    while chunk := f.read(1 << 20):  # 1 MB at a time
                        copy.write(chunk)
            raw_count = conn.execute("SELECT count(*) FROM acceslibre_raw").fetchone()[0]
            print(f"  {raw_count} rows read")

            # 3. Clean and insert into `places`.
            print("Writing places ...")
            cur.execute(TRANSFORM_SQL.read_text(encoding="utf-8"))

        total = conn.execute("SELECT count(*) FROM places").fetchone()[0]
        # Leaving the `with` block commits the transaction.

    print(f"Done in {time.monotonic() - started:.0f}s. places now holds {total} rows.")


if __name__ == "__main__":
    main()

