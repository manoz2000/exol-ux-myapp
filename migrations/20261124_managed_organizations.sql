-- Migration: 20261124_managed_organizations.sql
-- requires-feature: scim, managedAccess
--
-- Partner Hub C3c, item 3 (decision D4) — organization display names Hub pushes to
-- `PUT /api/managed-access/organizations`. Labels only: no digest, receipt, scope, deny, session or
-- other authorization code reads this table, so a wrong, stale or missing name never changes access.
-- `name_revision` only moves forward (an older delivery is ignored). Rows are never deleted. Purely
-- additive.

CREATE TABLE wv_managed_organizations (
  authority        varchar(512) NOT NULL,
  environment      varchar(64)  NOT NULL,
  organization_id  varchar(128) NOT NULL,
  name             varchar(240) NOT NULL,
  kind             varchar(32)  NOT NULL,
  name_revision    bigint       NOT NULL,
  updated_at       timestamptz  NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (authority, environment, organization_id)
);
