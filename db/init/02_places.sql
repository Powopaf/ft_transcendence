-- =====================================================================
-- 02_places.sql : accessible places, imported from the Acceslibre dataset
-- =====================================================================
-- Postgres runs every file in db/init/ in alphabetical order, ONCE,
-- the first time the database volume is created. After editing this file,
-- reset the database with:  docker compose down -v && docker compose up
--
-- How to read a column line:   column_name   TYPE   rules
--   NOT NULL      -> a value is required
--   DEFAULT x     -> value used when none is given
--   CHECK (...)   -> Postgres refuses rows that break this condition
-- A column with no NOT NULL can be NULL, meaning "unknown".

-- pg_trgm makes "search by part of a name" fast (e.g. "boulang" finds
-- "Boulangerie Dupont"). It ships with Postgres; this line just turns it on.
CREATE EXTENSION IF NOT EXISTS pg_trgm;

CREATE TABLE places (
    -- Acceslibre already gives each place a unique id (a UUID such as
    -- 7797ab24-c5d5-4ffb-b6a6-b975cea777c3). We reuse it, so re-importing
    -- the CSV updates the same rows instead of creating duplicates.
    id              uuid        PRIMARY KEY,

    name            text        NOT NULL,
    activite        text        NOT NULL DEFAULT 'Autre',   -- "Boulangerie", "Mairie", ...
    address         text,                                   -- "53 Rue de la Gare"
    postal_code     varchar(5),                             -- "95560"
    commune         text,                                   -- "Baillet-en-France"
    code_insee      varchar(5),
    website         text,

    -- Position on the map. "double precision" is a decimal number.
    -- The CHECKs reject impossible coordinates.
    latitude        double precision NOT NULL CHECK (latitude  BETWEEN -90  AND 90),
    longitude       double precision NOT NULL CHECK (longitude BETWEEN -180 AND 180),

    -- ===== The 7 accessibility criteria shown as filters on the map =====
    -- true = confirmed, false = confirmed absent, NULL = nobody filled it in.
    -- Keeping NULL separate from false matters: "unknown" is not "no".
    entree_accessible   boolean,   -- step-free entrance, ramp or lift
    stationnement_pmr   boolean,   -- disabled parking space
    sanitaires_adaptes  boolean,   -- accessible toilets
    malentendants       boolean,   -- equipment for hard of hearing (loop, LSF...)
    audiodescription    boolean,
    personnel_forme     boolean,   -- staff trained to welcome disabled people
    transport_proche    boolean,   -- public transport stop nearby

    -- Every other Acceslibre column (about 90 of them: number of steps,
    -- door width, slope...) kept as JSON, so nothing is lost. The API can
    -- read e.g.  raw->>'entree_largeur_mini'  to show "door width: 80 cm".
    raw             jsonb       NOT NULL DEFAULT '{}',

    imported_at     timestamptz NOT NULL DEFAULT now()
);

-- ===== Indexes =====
-- An index is like a book's index: it lets Postgres find rows without
-- reading all 600 000 of them. Add one for each column you often filter on.

-- "Which places are in the part of the map I'm looking at?"
CREATE INDEX places_lat_lng_idx   ON places (latitude, longitude);
-- "Places in postal code 75011" / "all the restaurants"
CREATE INDEX places_postal_idx    ON places (postal_code);
CREATE INDEX places_activite_idx  ON places (activite);
-- "Search by name" (uses pg_trgm, enabled above)
CREATE INDEX places_name_trgm_idx ON places USING gin (name gin_trgm_ops);
