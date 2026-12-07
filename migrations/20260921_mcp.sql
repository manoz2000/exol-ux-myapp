-- Migration: 20260921_mcp.sql
-- requires-feature: mcp
--
-- MCP server (spec: docs/superpowers/specs/2026-09-21-mcp-server-design.md §5, §9.4). Purely
-- additive: no existing table is touched. Consumers carry byte-identical copies and runMigrations
-- exits on a checksum mismatch. While the feature is in development (spec §5, P4 amendment) the file
-- may still be edited in place; each database that already ran it is reset by hand, then migrations
-- are re-run. The reset drops all five tables this file creates in ONE statement, listed so that
-- wv_mcp_exposures (whose FK references wv_mcp_targets) comes before wv_mcp_targets, and deletes
-- this file's wv_migrations row. It loses every token and write-log row in that database:
--   DROP TABLE IF EXISTS wv_mcp_exposures, wv_mcp_targets, wv_mcp_groups, wv_mcp_write_log,
--     wv_mcp_grants;
--   DELETE FROM wv_migrations WHERE version = 20260921 AND name = 'mcp';
--
-- This file originally also created a hand-built OAuth 2.1 authorization server (wv_oauth_clients,
-- wv_oauth_authorization_codes, wv_oauth_refresh_tokens, wv_oauth_access_tokens). That server was
-- retired in favor of the general OAuth authorization server (spec:
-- docs/superpowers/specs/2026-09-24-oauth-authorization-server-design.md, wv_oauth_store,
-- migrations/20260925_oauth.sql). Per binding Ruling 7 (2026-09-24 OAuth plan, Task 3b) the four
-- retired tables were removed from this file in place rather than cleaned up by a follow-on
-- migration, because no deployed environment (local or demo) had run this file's old shape at the
-- time. wv_mcp_grants no longer carries an OAuth-issued kind; every credential is a personal access
-- token (kind = 'pat'). wv_mcp_write_log.grant_id is a varchar (was uuid) so it can also reference an
-- OAuth grant id, and carries credential_kind ('pat' | 'oauth') recording which kind of credential
-- made the call.

-- One row per personal access token credential.
CREATE TABLE wv_mcp_grants (
    id            uuid NOT NULL,
    app_id        varchar(128) NOT NULL,
    kind          varchar(16) NOT NULL,
    user_name     varchar(128) NOT NULL,
    name          varchar(128) NOT NULL,
    token_hash    varchar(64),
    token_prefix  varchar(16),
    groups        text[] NOT NULL,
    read_only     boolean NOT NULL DEFAULT true,
    expires_at    timestamptz NOT NULL,
    revoked_at    timestamptz,
    revoked_by    varchar(128),
    last_used_at  timestamptz,
    created_at    timestamptz NOT NULL,
    created_by    varchar(128) NOT NULL,
    updated_at    timestamptz NOT NULL,
    updated_by    varchar(128) NOT NULL,
    CONSTRAINT wv_mcp_grants_pk PRIMARY KEY (id),
    CONSTRAINT wv_mcp_grants_kind_ck CHECK (kind = 'pat'),
    CONSTRAINT wv_mcp_grants_groups_ck CHECK (cardinality(groups) > 0)
);
CREATE UNIQUE INDEX wv_mcp_grants_u1 ON wv_mcp_grants(token_hash) WHERE token_hash IS NOT NULL;
CREATE INDEX wv_mcp_grants_user_idx ON wv_mcp_grants(app_id, user_name);

-- Projection of the code-declared groups. `enabled` is the admin's kill switch; the startup sync
-- never writes it. `roles` is the group's code `roles` (NULL = any mcp_user), projected for the
-- admin page only — access is always decided from the registry.
CREATE TABLE wv_mcp_groups (
    id            uuid NOT NULL,
    app_id        varchar(128) NOT NULL,
    group_id      varchar(40) NOT NULL,
    title         varchar(128) NOT NULL,
    description   text NOT NULL,
    roles         text[],
    active        boolean NOT NULL DEFAULT true,
    enabled       boolean NOT NULL DEFAULT true,
    created_at    timestamptz NOT NULL DEFAULT now(),
    created_by    varchar(128) NOT NULL,
    updated_at    timestamptz NOT NULL DEFAULT now(),
    updated_by    varchar(128) NOT NULL,
    CONSTRAINT wv_mcp_groups_pk PRIMARY KEY (id)
);
CREATE UNIQUE INDEX wv_mcp_groups_u1 ON wv_mcp_groups(app_id, group_id);

-- One row per code-declared target: a DataSource, action or metric exposed over MCP. The startup
-- sync owns kind, operations, description and active; description_override /
-- attribute_descriptions are the admin's per-environment wording and the sync never writes them.
-- The override is a property of the target, so an agent sees the same text whichever of the
-- target's groups its token carries.
CREATE TABLE wv_mcp_targets (
    id                      uuid NOT NULL,
    app_id                  varchar(128) NOT NULL,
    kind                    varchar(16) NOT NULL,
    target_id               varchar(128) NOT NULL,
    operations              text[] NOT NULL,
    description             text NOT NULL,
    description_override    text,
    attribute_descriptions  jsonb,
    active                  boolean NOT NULL DEFAULT true,
    created_at              timestamptz NOT NULL DEFAULT now(),
    created_by              varchar(128) NOT NULL,
    updated_at              timestamptz NOT NULL DEFAULT now(),
    updated_by              varchar(128) NOT NULL,
    CONSTRAINT wv_mcp_targets_pk PRIMARY KEY (id),
    CONSTRAINT wv_mcp_targets_u1 UNIQUE (app_id, kind, target_id),
    CONSTRAINT wv_mcp_targets_kind_ck CHECK (kind IN ('datasource', 'action', 'metric')),
    CONSTRAINT wv_mcp_targets_attr_ck CHECK (attribute_descriptions IS NULL OR kind = 'datasource')
);

-- One row per (target, group) link. `enabled` is the admin's per-link kill switch; the startup sync
-- never writes it.
CREATE TABLE wv_mcp_exposures (
    id            uuid NOT NULL,
    app_id        varchar(128) NOT NULL,
    kind          varchar(16) NOT NULL,
    target_id     varchar(128) NOT NULL,
    group_id      varchar(40) NOT NULL,
    active        boolean NOT NULL DEFAULT true,
    enabled       boolean NOT NULL DEFAULT true,
    created_at    timestamptz NOT NULL DEFAULT now(),
    created_by    varchar(128) NOT NULL,
    updated_at    timestamptz NOT NULL DEFAULT now(),
    updated_by    varchar(128) NOT NULL,
    CONSTRAINT wv_mcp_exposures_pk PRIMARY KEY (id),
    CONSTRAINT wv_mcp_exposures_target_fk FOREIGN KEY (app_id, kind, target_id) REFERENCES wv_mcp_targets (app_id, kind, target_id)
);
CREATE UNIQUE INDEX wv_mcp_exposures_u1 ON wv_mcp_exposures(app_id, kind, target_id, group_id);

-- One row per COMMITTED write tool call: the persisted link between an MCP call and the wv_audit
-- rows it caused (spec §9.4). Written on the write's own transaction. First written in phase 2.
-- grant_id is a varchar, not a uuid: it references either a wv_mcp_grants.id (PAT, a uuid) or a
-- wv_oauth_store grant id (spec 2026-09-24-oauth-authorization-server-design.md §5.1, an opaque
-- oidc-provider id, not a uuid) — credential_kind says which.
CREATE TABLE wv_mcp_write_log (
    id            uuid NOT NULL,
    app_id        varchar(128) NOT NULL,
    grant_id      varchar(128) NOT NULL,
    user_name     varchar(128) NOT NULL,
    group_id      varchar(40),
    tool          varchar(64) NOT NULL,
    kind          varchar(16) NOT NULL,
    target_id     varchar(128) NOT NULL,
    operation     varchar(16) NOT NULL,
    pk_values     text[] NOT NULL DEFAULT '{}',
    row_count     integer NOT NULL DEFAULT 0,
    track_id      varchar(40),
    credential_kind varchar(8) NOT NULL DEFAULT 'pat',
    started_at    timestamptz NOT NULL,
    finished_at   timestamptz NOT NULL,
    CONSTRAINT wv_mcp_write_log_pk PRIMARY KEY (id),
    CONSTRAINT wv_mcp_write_log_kind_ck CHECK (kind IN ('datasource', 'action')),
    CONSTRAINT wv_mcp_write_log_op_ck CHECK (operation IN ('insert', 'update', 'delete', 'call')),
    CONSTRAINT wv_mcp_write_log_cred_kind_ck CHECK (credential_kind IN ('pat', 'oauth'))
);
CREATE INDEX wv_mcp_write_log_target_idx ON wv_mcp_write_log(app_id, target_id, finished_at);
CREATE INDEX wv_mcp_write_log_grant_idx ON wv_mcp_write_log(grant_id);

-- Holding this role (or admin) is what lets a user mint and use MCP tokens.
INSERT INTO wv_roles(role_code, role_name, description, created_at, created_by, updated_at,
    updated_by, start_date, app_id)
VALUES
    ('mcp_user', 'MCP User', 'May create and use MCP access tokens', NOW(),
        'system', NOW(), 'system', NOW(), 'core')
ON CONFLICT (role_code) DO NOTHING;
