-- Migration: 20261121_permission_grants.sql
--
-- Written by `pnpm wayvo grants:new` from the permissions' defaultRoles. Each grant joins wv_roles,
-- so a role this database does not have is skipped. Runs once per database (ON CONFLICT DO
-- NOTHING): a grant an administrator removes later stays removed. It only adds grants; removing
-- a default is a hand-written migration.

-- core.dataInspector.inspect
INSERT INTO wv_role_permissions (app_id, role_code, permission_key, granted_by, granted_at)
SELECT r.app_id, r.role_code, 'core.dataInspector.inspect', 'migration', now()
  FROM wv_roles r
 WHERE r.role_code IN ('admin', 'app_admin')
ON CONFLICT (app_id, role_code, permission_key) DO NOTHING;
