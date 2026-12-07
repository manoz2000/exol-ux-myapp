-- Migration: 20261029_oauth_machine_clients.sql
--
-- OAuth machine clients (spec docs/superpowers/specs/2026-10-28-oauth-machine-clients-design.md,
-- plan docs/superpowers/plans/2026-10-28-oauth-machine-clients.md "Contracts"). A server-to-server
-- client owns one dedicated machine user (wv_users.password_hash = 'APP', user_name 'wvm.<client_id>');
-- a client_credentials token (wv_oauth_store model 'ClientCredentials') is linked one-to-one to a
-- fixed-lifetime wv_user_sessions row of session_kind 'machine'.
--
-- Additive. Every pending migration runs in ONE transaction, so nothing here scans or indexes a
-- large table: wv_user_sessions, its archive and wv_audit_events get metadata-only changes (a
-- constant DEFAULT needs no rewrite; CHECKs are NOT VALID and validated by a later release). The
-- token-to-session link lives on the small, short-lived wv_oauth_store row, so every lookup reaches
-- the session by its primary key.

CREATE TABLE IF NOT EXISTS wv_oauth_machine_clients (
    app_id                      varchar(40)  NOT NULL,
    client_id                   varchar(128) NOT NULL,
    user_name                   varchar(128) NOT NULL REFERENCES wv_users(user_name),
    name                        varchar(200) NOT NULL,
    status                      varchar(16)  NOT NULL,
    secret_hash                 char(64)     NOT NULL,
    previous_secret_hash        char(64),
    previous_secret_expires_at  timestamptz,
    allowed_resources           text[]       NOT NULL DEFAULT '{}',
    allowed_scopes              text[]       NOT NULL DEFAULT '{}',
    access_token_seconds        integer,
    created_at                  timestamptz  NOT NULL,
    created_by                  varchar(128) NOT NULL,
    updated_at                  timestamptz  NOT NULL,
    updated_by                  varchar(128) NOT NULL,
    disabled_at                 timestamptz,
    disabled_by                 varchar(128),
    CONSTRAINT wv_oauth_machine_clients_pk PRIMARY KEY (app_id, client_id),
    -- One machine user belongs to one client, ever.
    CONSTRAINT wv_oauth_machine_clients_user_uk UNIQUE (user_name),
    CONSTRAINT wv_oauth_machine_clients_status_chk CHECK (status IN ('active', 'disabled')),
    CONSTRAINT wv_oauth_machine_clients_ttl_chk
        CHECK (access_token_seconds IS NULL OR access_token_seconds BETWEEN 60 AND 3600),
    CONSTRAINT wv_oauth_machine_clients_prev_chk
        CHECK ((previous_secret_hash IS NULL) = (previous_secret_expires_at IS NULL))
);

ALTER TABLE wv_user_sessions
    ADD COLUMN IF NOT EXISTS session_kind varchar(16) NOT NULL DEFAULT 'web',
    ADD COLUMN IF NOT EXISTS oauth_client_id varchar(128);
ALTER TABLE wv_user_sessions DROP CONSTRAINT IF EXISTS wv_user_sessions_kind_chk;
ALTER TABLE wv_user_sessions ADD CONSTRAINT wv_user_sessions_kind_chk
    CHECK (session_kind IN ('web', 'machine')) NOT VALID;

ALTER TABLE wv_user_sessions_arch
    ADD COLUMN IF NOT EXISTS session_kind varchar(16) NOT NULL DEFAULT 'web',
    ADD COLUMN IF NOT EXISTS oauth_client_id varchar(128);

ALTER TABLE wv_audit_events ADD COLUMN IF NOT EXISTS credential jsonb;
ALTER TABLE wv_audit_events DROP CONSTRAINT IF EXISTS wv_audit_events_credential_chk;
ALTER TABLE wv_audit_events ADD CONSTRAINT wv_audit_events_credential_chk
    CHECK (credential IS NULL OR jsonb_typeof(credential) = 'object') NOT VALID;

ALTER TABLE wv_oauth_store ADD COLUMN IF NOT EXISTS session_id varchar(40);
CREATE UNIQUE INDEX IF NOT EXISTS wv_oauth_store_session_uk
    ON wv_oauth_store (session_id) WHERE session_id IS NOT NULL;
