CREATE TABLE IF NOT EXISTS trainers (
    id        SERIAL PRIMARY KEY,
    name      TEXT NOT NULL UNIQUE,
    specialty TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS sessions (
    id           SERIAL PRIMARY KEY,
    title        TEXT        NOT NULL,
    trainer_id   INT         NOT NULL REFERENCES trainers(id),
    starts_at    TIMESTAMPTZ NOT NULL,
    duration_min INT         NOT NULL CHECK (duration_min > 0),
    capacity     INT         NOT NULL CHECK (capacity > 0),
    location     TEXT        NOT NULL,
    created_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (title, starts_at)
);

CREATE TABLE IF NOT EXISTS bookings (
    id            SERIAL PRIMARY KEY,
    session_id    INT         NOT NULL REFERENCES sessions(id),
    member_id     INT         NOT NULL,
    status        TEXT        NOT NULL DEFAULT 'booked'
                  CHECK (status IN ('booked', 'attended', 'cancelled')),
    checked_in_at TIMESTAMPTZ,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);
-- a member holds at most one live booking per session (cancelled ones do not count)
CREATE UNIQUE INDEX IF NOT EXISTS uq_live_booking
    ON bookings (session_id, member_id) WHERE status <> 'cancelled';
CREATE INDEX IF NOT EXISTS idx_bookings_member  ON bookings (member_id);
-- the daily export reads "rows changed on day X"
CREATE INDEX IF NOT EXISTS idx_bookings_updated ON bookings (updated_at);

INSERT INTO trainers (name, specialty) VALUES
    ('Nadia Rahman',  'HIIT'),
    ('Tanvir Hasan',  'Strength'),
    ('Farzana Akter', 'Yoga'),
    ('Rakib Chowdhury', 'Zumba')
ON CONFLICT (name) DO NOTHING;
