-- requires-feature: managedAccess
-- Migration: 20261123_permission_grants.sql
--
-- Partner Hub C4: gated, so a database whose apps never turn managed access on gets no rows from this
-- file (the permissions are switched off there anyway). Turning it on later applies it then.
--
-- Written by `pnpm wayvo grants:new` from the permissions' defaultRoles. Each grant joins wv_roles,
-- so a role this database does not have is skipped. Runs once per database (ON CONFLICT DO
-- NOTHING): a grant an administrator removes later stays removed. It only adds grants; removing
-- a default is a hand-written migration.

-- core.managedAccess.export
INSERT INTO wv_role_permissions (app_id, role_code, permission_key, granted_by, granted_at)
SELECT r.app_id, r.role_code, 'core.managedAccess.export', 'migration', now()
  FROM wv_roles r
 WHERE r.role_code IN ('admin')
ON CONFLICT (app_id, role_code, permission_key) DO NOTHING;
