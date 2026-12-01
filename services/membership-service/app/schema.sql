CREATE TABLE IF NOT EXISTS plans (
    id            SERIAL PRIMARY KEY,
    code          TEXT          NOT NULL UNIQUE,
    name          TEXT          NOT NULL,
    duration_days INT           NOT NULL CHECK (duration_days > 0),
    price         NUMERIC(10,2) NOT NULL CHECK (price >= 0),
    currency      TEXT          NOT NULL DEFAULT 'BDT'
);

CREATE TABLE IF NOT EXISTS subscriptions (
    id          SERIAL PRIMARY KEY,
    member_id   INT         NOT NULL,
    plan_id     INT         NOT NULL REFERENCES plans(id),
    start_date  DATE        NOT NULL,
    end_date    DATE        NOT NULL,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_subscriptions_member ON subscriptions (member_id, end_date);

CREATE TABLE IF NOT EXISTS payments (
    id              SERIAL PRIMARY KEY,
    member_id       INT           NOT NULL,
    subscription_id INT           REFERENCES subscriptions(id),
    amount          NUMERIC(10,2) NOT NULL CHECK (amount >= 0),
    currency        TEXT          NOT NULL DEFAULT 'BDT',
    status          TEXT          NOT NULL CHECK (status IN ('succeeded', 'failed', 'refunded')),
    method          TEXT          NOT NULL DEFAULT 'card-demo',
    created_at      TIMESTAMPTZ   NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ   NOT NULL DEFAULT now()
);
-- the daily export reads "rows changed on day X"
CREATE INDEX IF NOT EXISTS idx_payments_updated ON payments (updated_at);

INSERT INTO plans (code, name, duration_days, price) VALUES
    ('monthly',   'Monthly',   30,   2500.00),
    ('quarterly', 'Quarterly', 90,   6500.00),
    ('yearly',    'Yearly',    365, 22000.00)
ON CONFLICT (code) DO NOTHING;
