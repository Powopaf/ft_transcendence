-- Case-insensitive text type for usernames and emails
CREATE EXTENSION IF NOT EXISTS citext;

-- ===== USERS: authentication + profile =====
CREATE TABLE users (
    id             serial PRIMARY KEY,
    username       citext      NOT NULL UNIQUE,
    email          citext      NOT NULL UNIQUE,
    password_hash  text        NOT NULL,          -- hash from the app, never the raw password
    display_name   text,
    bio            text,
    avatar_path    text        NOT NULL DEFAULT '/avatars/default.png',
    is_online      boolean     NOT NULL DEFAULT false,
    last_seen_at   timestamptz,
    created_at     timestamptz NOT NULL DEFAULT now(),
    updated_at     timestamptz NOT NULL DEFAULT now(),

    CONSTRAINT username_format CHECK (username ~ '^[A-Za-z0-9_]{3,20}$')
);

-- ===== Auto-update updated_at =====
CREATE FUNCTION set_updated_at() RETURNS trigger AS $$
BEGIN
    NEW.updated_at = now();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER users_updated_at
    BEFORE UPDATE ON users
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();