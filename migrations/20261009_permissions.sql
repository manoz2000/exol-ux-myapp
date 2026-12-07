-- Migration: 20261009_permissions.sql
--
-- Code-defined permissions, admin-managed roles (specs:
-- docs/superpowers/specs/2026-10-08-roles-and-permissions-design.md, as revised by
-- docs/superpowers/specs/2026-10-09-core-roles-grants-in-migrations-design.md §3, §4, §6).
--
-- Unconditional: every deployment authorizes through these tables. Additive only: wv_user_roles gains
-- one index, and wv_roles and the init migration are not edited. Re-runnable: every table, index and
-- sequence is guarded. No functions and no views: the permission model keeps no policy in SQL. The
-- default grants are in 20261009_permissions_grants.sql; `root` is removed by 20261009_remove_root.sql.
--
-- Runs inside the migration runner's single transaction under its advisory lock, so it holds no
-- transaction control and no CONCURRENTLY.

-- ---------------------------------------------------------------------------
-- Grants (spec 2026-10-09 §4.2). One table for every app on the database; a row is effective only as
-- one of the three kinds the spec lists, anything else is inert. No foreign key to a catalog: a
-- permission is defined in code, and a grant of a key the running build does not know is inert.
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS wv_role_permissions (
    app_id          varchar(128) NOT NULL,
    role_code       varchar(128) NOT NULL REFERENCES wv_roles(role_code),
    permission_key  varchar(128) NOT NULL,
    granted_by      varchar(128) NOT NULL,
    granted_at      timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT wv_role_permissions_pk PRIMARY KEY (app_id, role_code, permission_key)
);
CREATE INDEX IF NOT EXISTS wv_role_permissions_n1 ON wv_role_permissions (role_code);

-- Access loading reads a user's assignments by user_name alone.
CREATE INDEX IF NOT EXISTS wv_user_roles_n9 ON wv_user_roles (user_name);

-- ---------------------------------------------------------------------------
-- Authorization versions. The 'core' row is the shared version (bumped by every role mutation, by
-- account lifecycle changes and by a migration run that applied a file), not a deployment. A missing
-- row reads as the column default, version 1.
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS wv_authz_versions (
    app_id      varchar(128) PRIMARY KEY,
    version     bigint NOT NULL DEFAULT 1,
    updated_at  timestamptz NOT NULL DEFAULT now()
);
INSERT INTO wv_authz_versions (app_id) VALUES ('core') ON CONFLICT DO NOTHING;
-- Versions come from a sequence: nextval is never rolled back, so a version a rolled-back
-- transaction used is never handed out again (a stamp read inside that transaction stays stale).
CREATE SEQUENCE IF NOT EXISTS wv_authz_version_seq START WITH 2;

-- ---------------------------------------------------------------------------
-- Delegations for user-owned background work. Written only by the mutation service.
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS wv_permission_delegations (
    id               varchar(64) PRIMARY KEY,
    app_id           varchar(128) NOT NULL,
    workflow_id      varchar(64) NOT NULL,
    delegator        varchar(128) NOT NULL,
    permission_keys  text[] NOT NULL,
    expires_at       timestamptz NOT NULL,
    created_by       varchar(128) NOT NULL,
    created_at       timestamptz NOT NULL DEFAULT now(),
    revoked_at       timestamptz,
    revoked_by       varchar(128)
);
CREATE INDEX IF NOT EXISTS wv_permission_delegations_n1 ON wv_permission_delegations (app_id, workflow_id);
