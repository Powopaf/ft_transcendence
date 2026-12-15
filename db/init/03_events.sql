-- =====================================================================
-- 03_events.sql : meetups for disabled people, and helpers who join them
-- =====================================================================
-- Runs after 01_schema.sql (users) and 02_places.sql (places), because
-- the tables below point to both.
--
-- New idea in this file: REFERENCES (a "foreign key").
--   organizer_id integer REFERENCES users(id)
-- means "this number must be the id of an existing user". Postgres refuses
-- an event whose organizer doesn't exist. ON DELETE says what happens to
-- the event when that user or place is deleted later.

-- An ENUM is a type with a fixed list of allowed values.
CREATE TYPE participant_role AS ENUM ('participant', 'helper');

CREATE TABLE events (
    id              serial      PRIMARY KEY,

    -- Delete the user -> their events are deleted too (CASCADE).
    organizer_id    integer     NOT NULL REFERENCES users(id) ON DELETE CASCADE,

    title           text        NOT NULL CHECK (length(title) BETWEEN 3 AND 120),
    description     text,

    -- Where it happens: either a place from the map...
    -- (if that place disappears from the data, keep the event, just forget the link)
    place_id        uuid        REFERENCES places(id) ON DELETE SET NULL,
    -- ...or a free address with its own coordinates (a park, a street corner).
    address         text,
    latitude        double precision CHECK (latitude  BETWEEN -90  AND 90),
    longitude       double precision CHECK (longitude BETWEEN -180 AND 180),

    starts_at       timestamptz NOT NULL,
    ends_at         timestamptz,

    max_participants integer    CHECK (max_participants > 0),   -- NULL = no limit
    helpers_wanted   integer    NOT NULL DEFAULT 0 CHECK (helpers_wanted >= 0),

    is_cancelled    boolean     NOT NULL DEFAULT false,
    created_at      timestamptz NOT NULL DEFAULT now(),
    updated_at      timestamptz NOT NULL DEFAULT now(),

    -- A CHECK can also compare several columns of the same row:
    CONSTRAINT ends_after_start CHECK (ends_at IS NULL OR ends_at > starts_at),
    -- an event needs a location: a place, or both coordinates.
    CONSTRAINT has_location CHECK (
        place_id IS NOT NULL OR (latitude IS NOT NULL AND longitude IS NOT NULL)
    )
);

-- Reuse the set_updated_at() function your colleague wrote in 01_schema.sql.
CREATE TRIGGER events_updated_at
    BEFORE UPDATE ON events
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE INDEX events_starts_at_idx  ON events (starts_at);     -- "upcoming events"
CREATE INDEX events_place_idx      ON events (place_id);      -- "events at this place"
CREATE INDEX events_organizer_idx  ON events (organizer_id);  -- "my events"
CREATE INDEX events_lat_lng_idx    ON events (latitude, longitude);


-- ===== Who joins which event =====
-- One row = one user signed up to one event, as a participant or a helper.
-- This is a "join table": it links two tables in a many-to-many way
-- (one user joins many events, one event has many users).
CREATE TABLE event_participants (
    event_id    integer          NOT NULL REFERENCES events(id) ON DELETE CASCADE,
    user_id     integer          NOT NULL REFERENCES users(id)  ON DELETE CASCADE,
    role        participant_role NOT NULL DEFAULT 'participant',
    -- Optional note, e.g. "wheelchair user, need help with the stairs"
    -- or for a helper "I can drive two people".
    note        text,
    joined_at   timestamptz      NOT NULL DEFAULT now(),

    -- A PRIMARY KEY made of two columns: the same user can't join the
    -- same event twice.
    PRIMARY KEY (event_id, user_id)
);

CREATE INDEX event_participants_user_idx ON event_participants (user_id);  -- "events I joined"
