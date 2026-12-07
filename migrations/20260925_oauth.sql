-- Migration: 20260925_oauth.sql
-- General OAuth authorization server storage (spec 2026-09-24 §5.1). One row per oidc-provider
-- model instance, plus our own 'WayvoClient' registry rows. Token models store sha256(id) only.
CREATE TABLE IF NOT EXISTS wv_oauth_store (
    app_id       varchar(128) NOT NULL,
    model        varchar(40)  NOT NULL,
    id           varchar(512) NOT NULL,
    payload      jsonb        NOT NULL,
    grant_id     varchar(128),
    uid          varchar(128),
    user_code    varchar(128),
    account_id   varchar(128),
    client_id    varchar(512),
    expires_at   timestamptz,
    consumed_at  timestamptz,
    label        varchar(256),
    auth_time    timestamptz,
    last_used_at timestamptz,
    web_session_id varchar(40),
    created_at   timestamptz  NOT NULL DEFAULT now(),
    CONSTRAINT wv_oauth_store_pk PRIMARY KEY (app_id, model, id)
);
CREATE INDEX IF NOT EXISTS wv_oauth_store_grant_ix   ON wv_oauth_store (app_id, grant_id)  WHERE grant_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS wv_oauth_store_uid_ix     ON wv_oauth_store (app_id, uid)       WHERE uid IS NOT NULL;
CREATE INDEX IF NOT EXISTS wv_oauth_store_ucode_ix   ON wv_oauth_store (app_id, user_code) WHERE user_code IS NOT NULL;
CREATE INDEX IF NOT EXISTS wv_oauth_store_account_ix ON wv_oauth_store (account_id, app_id, model) WHERE account_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS wv_oauth_store_client_ix  ON wv_oauth_store (app_id, client_id, model) WHERE client_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS wv_oauth_store_expires_ix ON wv_oauth_store (expires_at)        WHERE expires_at IS NOT NULL;
