CREATE SCHEMA IF NOT EXISTS cern_auth;
CREATE TABLE cern_auth.consumer (
    consumer_id uuid PRIMARY KEY,
    client_id varchar(64) UNIQUE NOT NULL,
    secret_hash varchar(255) NOT NULL,
    role varchar(32) NOT NULL CHECK(role IN ('OUTREACH_OPERATOR','OUTREACH_VIEWER','OUTREACH_REPORTER')),
    enabled boolean NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now()
);
