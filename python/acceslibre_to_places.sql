-- =====================================================================
-- acceslibre_to_places.sql : turn raw CSV rows into clean `places` rows
-- =====================================================================
-- import_acceslibre.py first copies the CSV as-is into a temporary table
-- `acceslibre_raw`, where every column is text ("True", "False", "", "80.0").
-- This file reads that table and writes typed, cleaned rows into `places`.
-- It is plain SQL: you can read it top to bottom like a recipe.

-- Helper: CSV text -> boolean. "True" -> true, "False" -> false,
-- anything else (empty) -> NULL (unknown).
-- pg_temp. means the function only exists during this import session.
CREATE FUNCTION pg_temp.to_bool(v text) RETURNS boolean AS $$
    SELECT CASE lower(trim(v))
        WHEN 'true'  THEN true
        WHEN 'false' THEN false
        ELSE NULL
    END;
$$ LANGUAGE sql IMMUTABLE;

-- Helper: combine several yes/no/unknown answers into one.
-- true if any is true, false if at least one is false and none is true,
-- NULL if all are unknown. (Same rule as the Next.js prototype.)
CREATE FUNCTION pg_temp.any_true(VARIADIC vals boolean[]) RETURNS boolean AS $$
    SELECT CASE
        WHEN true  = ANY(vals) THEN true
        WHEN false = ANY(vals) THEN false
        ELSE NULL
    END;
$$ LANGUAGE sql IMMUTABLE;


-- INSERT ... SELECT : insert the result of a query instead of typed values.
INSERT INTO places (
    id, name, activite, address, postal_code, commune, code_insee, website,
    latitude, longitude,
    entree_accessible, stationnement_pmr, sanitaires_adaptes,
    malentendants, audiodescription, personnel_forme, transport_proche,
    raw, imported_at
)
-- DISTINCT ON (id): if the same place appears twice, keep only one row.
SELECT DISTINCT ON (r.id)
    r.id::uuid,                                   -- ::uuid converts text to uuid
    trim(r.name),
    coalesce(nullif(trim(r.activite), ''), 'Autre'),  -- nullif('', '') = NULL; coalesce picks the first non-NULL
    nullif(concat_ws(' ', nullif(r.numero, ''), coalesce(nullif(r.voie, ''), nullif(r.lieu_dit, ''))), ''),
    nullif(r.postal_code, ''),
    nullif(r.commune, ''),
    nullif(r.code_insee, ''),
    nullif(r.site_internet, ''),
    r.latitude::double precision,
    r.longitude::double precision,

    -- Entrance is accessible if it is step-free, marked "PMR", has a ramp,
    -- or has an accessible lift.
    pg_temp.any_true(
        pg_temp.to_bool(r.entree_plain_pied),
        pg_temp.to_bool(r.entree_pmr),
        CASE r.entree_marches_rampe
            WHEN 'fixe'     THEN true
            WHEN 'amovible' THEN true
            WHEN 'aucune'   THEN false
        END,
        pg_temp.to_bool(r.entree_ascenseur_pmr)
    ),
    pg_temp.any_true(pg_temp.to_bool(r.stationnement_pmr), pg_temp.to_bool(r.stationnement_ext_pmr)),
    pg_temp.to_bool(r.sanitaires_adaptes),
    pg_temp.to_bool(r.accueil_equipements_malentendants_presence),
    pg_temp.to_bool(r.accueil_audiodescription_presence),
    CASE r.accueil_personnels
        WHEN 'formés'     THEN true
        WHEN 'non-formés' THEN false
        WHEN 'aucun'      THEN false
    END,
    pg_temp.to_bool(r.transport_station_presence),

    -- All non-empty columns of the row, as JSON: {"entree_marches": "1.0", ...}
    (SELECT jsonb_object_agg(key, value)
       FROM jsonb_each_text(to_jsonb(r))
      WHERE value <> ''),
    now()
FROM acceslibre_raw AS r
-- Skip unusable rows: no position, impossible coordinates (a handful of
-- rows have typos like longitude 6865202), or a placeholder name like ".".
WHERE r.latitude  ~ '^-?[0-9]+(\.[0-9]+)?$'
  AND r.longitude ~ '^-?[0-9]+(\.[0-9]+)?$'
  AND r.latitude::double precision  BETWEEN -90  AND 90
  AND r.longitude::double precision BETWEEN -180 AND 180
  AND length(regexp_replace(r.name, '[[:space:][:punct:]]', '', 'g')) >= 2
ORDER BY r.id

-- "Upsert": if a place with this id already exists (you are re-importing a
-- newer CSV), update it instead of failing. Events linked to it are kept.
ON CONFLICT (id) DO UPDATE SET
    name               = EXCLUDED.name,      -- EXCLUDED = the row we tried to insert
    activite           = EXCLUDED.activite,
    address            = EXCLUDED.address,
    postal_code        = EXCLUDED.postal_code,
    commune            = EXCLUDED.commune,
    code_insee         = EXCLUDED.code_insee,
    website            = EXCLUDED.website,
    latitude           = EXCLUDED.latitude,
    longitude          = EXCLUDED.longitude,
    entree_accessible  = EXCLUDED.entree_accessible,
    stationnement_pmr  = EXCLUDED.stationnement_pmr,
    sanitaires_adaptes = EXCLUDED.sanitaires_adaptes,
    malentendants      = EXCLUDED.malentendants,
    audiodescription   = EXCLUDED.audiodescription,
    personnel_forme    = EXCLUDED.personnel_forme,
    transport_proche   = EXCLUDED.transport_proche,
    raw                = EXCLUDED.raw,
    imported_at        = EXCLUDED.imported_at;
