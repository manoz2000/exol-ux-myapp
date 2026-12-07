-- Migration: 20261124_scope_user_versions.sql
-- requires-feature: scopeAuthority
--
-- Partner Hub C5, decision D3 — per-person authorization versions in an AUTHORITY app (Partner Hub):
-- the same table a managed app gets from 20261121_managed_user_versions.sql (gated on scim and
-- managedAccess), which the generated scope policies, the access statement, the delegation reload and
-- the 30 s poll already read by name. Reusing it keeps the generated policy text, and so every managed
-- consumer's startup check, unchanged. The name says "managed"; the meaning is "a person's
-- authorization version". `bumpScopeVersions` writes it. Purely additive; a no-op where it exists.

CREATE TABLE IF NOT EXISTS wv_managed_user_versions (
  user_name   varchar(128) PRIMARY KEY,
  version     bigint NOT NULL,
  updated_at  timestamptz NOT NULL DEFAULT clock_timestamp()
);

CREATE INDEX IF NOT EXISTS wv_managed_user_versions_updated ON wv_managed_user_versions (updated_at);
