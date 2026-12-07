-- Migration: 20261121_managed_user_versions.sql
-- requires-feature: scim, managedAccess
--
-- Partner Hub C2b, item 2 — per-person authorization versions. A managed subject's grant, policy,
-- assignment or account-date change bumps only that person's row here (and NOTIFYs
-- `authzUserChanged`), instead of the app-wide `wv_authz_versions` row that invalidated every user's
-- access and scope handle. Values come from the shared `wv_authz_version_seq`. Purely additive.

CREATE TABLE wv_managed_user_versions (
  user_name   varchar(128) PRIMARY KEY,
  version     bigint NOT NULL,
  updated_at  timestamptz NOT NULL DEFAULT clock_timestamp()
);

CREATE INDEX wv_managed_user_versions_updated ON wv_managed_user_versions (updated_at);
