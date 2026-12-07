-- Migration: 20260915_scim.sql
-- requires-feature: scim
--
-- SCIM 2.0 provisioning (spec: docs/superpowers/specs/2026-09-15-scim-provisioning-design.md §5).
-- Purely additive: wv_users, wv_roles and wv_user_roles are NOT touched. SCIM identity lives in
-- its own map because wv_users is global (no app_id) while a SCIM connector is per-app, so two
-- apps sharing a schema can provision the same person and each needs its own opaque id.

CREATE TABLE wv_scim_connectors (
    id            uuid NOT NULL,
    app_id        varchar(128) NOT NULL,
    name          varchar(128) NOT NULL,
    token_hash    text NOT NULL,
    token_prefix  text NOT NULL,
    active        boolean NOT NULL DEFAULT true,
    last_used_at  timestamptz,
    created_at    timestamptz NOT NULL,
    created_by    varchar(128) NOT NULL,
    updated_at    timestamptz NOT NULL,
    updated_by    varchar(128) NOT NULL,
    CONSTRAINT wv_scim_connectors_pk PRIMARY KEY (id)
);
CREATE UNIQUE INDEX wv_scim_connectors_u1 ON wv_scim_connectors(token_hash);
CREATE INDEX wv_scim_connectors_app_id_idx ON wv_scim_connectors(app_id);

CREATE TABLE wv_scim_resources (
    app_id        varchar(128) NOT NULL,
    scim_id       uuid NOT NULL,
    resource_type varchar(16) NOT NULL,
    external_id   varchar(256),
    target_key    varchar(128),
    display_name  varchar(256),
    connector_id  uuid NOT NULL,
    version       integer NOT NULL DEFAULT 1,
    active        boolean NOT NULL DEFAULT true,
    created_at    timestamptz NOT NULL,
    created_by    varchar(128) NOT NULL,
    updated_at    timestamptz NOT NULL,
    updated_by    varchar(128) NOT NULL,
    CONSTRAINT wv_scim_resources_pk PRIMARY KEY (app_id, scim_id),
    CONSTRAINT wv_scim_resources_type_ck CHECK (resource_type IN ('User', 'Group'))
);

CREATE UNIQUE INDEX wv_scim_resources_u1
    ON wv_scim_resources(app_id, resource_type, external_id)
    WHERE external_id IS NOT NULL;

-- One SCIM User resource per Wayvo user per app. Without this, a connector retrying a create
-- after a timeout can bind two scim_ids to one user_name, and a later deactivate would revoke
-- roles the other resource still believes it granted.
CREATE UNIQUE INDEX wv_scim_resources_u2
    ON wv_scim_resources(app_id, target_key)
    WHERE resource_type = 'User' AND target_key IS NOT NULL;

CREATE TABLE wv_scim_group_members (
    app_id        varchar(128) NOT NULL,
    scim_group_id uuid NOT NULL,
    scim_user_id  uuid NOT NULL,
    created_at    timestamptz NOT NULL,
    created_by    varchar(128) NOT NULL,
    CONSTRAINT wv_scim_group_members_pk PRIMARY KEY (app_id, scim_group_id, scim_user_id)
);
CREATE INDEX wv_scim_group_members_user_idx ON wv_scim_group_members(app_id, scim_user_id);

CREATE TABLE wv_scim_group_roles (
    app_id        varchar(128) NOT NULL,
    scim_group_id uuid NOT NULL,
    role_code     varchar(128) NOT NULL,
    created_at    timestamptz NOT NULL,
    created_by    varchar(128) NOT NULL,
    updated_at    timestamptz NOT NULL,
    updated_by    varchar(128) NOT NULL,
    CONSTRAINT wv_scim_group_roles_pk PRIMARY KEY (app_id, scim_group_id, role_code)
);

-- The role carried by the synthetic session the SCIM token verifier mints. It is granted ONLY on
-- ScimUsersDS and ScimGroupsDS, query-only. It must never be assigned to a human; the admin role
-- picker filters it out. See spec §7.2.
INSERT INTO wv_roles(role_code, role_name, description, created_at, created_by, updated_at,
    updated_by, start_date, app_id)
VALUES ('scim_service', 'SCIM Service', 'Internal role for SCIM provisioning connectors. Not assignable to users.',
    NOW(), 'system', NOW(), 'system', NOW(), 'core')
ON CONFLICT (role_code) DO NOTHING;
