-- Migration: 20261114_permission_grants.sql
--
-- Written by `pnpm wayvo grants:new` from the permissions' defaultRoles. Each grant joins wv_roles,
-- so a role this database does not have is skipped. Runs once per database (ON CONFLICT DO
-- NOTHING): a grant an administrator removes later stays removed. It only adds grants; removing
-- a default is a hand-written migration.

-- core.flowProduction.manage
INSERT INTO wv_role_permissions (app_id, role_code, permission_key, granted_by, granted_at)
SELECT r.app_id, r.role_code, 'core.flowProduction.manage', 'migration', now()
  FROM wv_roles r
 WHERE r.role_code IN ('admin')
ON CONFLICT (app_id, role_code, permission_key) DO NOTHING;

-- core.flowProduction.run
INSERT INTO wv_role_permissions (app_id, role_code, permission_key, granted_by, granted_at)
SELECT r.app_id, r.role_code, 'core.flowProduction.run', 'migration', now()
  FROM wv_roles r
 WHERE r.role_code IN ('admin')
ON CONFLICT (app_id, role_code, permission_key) DO NOTHING;

-- core.flowProduction.read
INSERT INTO wv_role_permissions (app_id, role_code, permission_key, granted_by, granted_at)
SELECT r.app_id, r.role_code, 'core.flowProduction.read', 'migration', now()
  FROM wv_roles r
 WHERE r.role_code IN ('admin')
ON CONFLICT (app_id, role_code, permission_key) DO NOTHING;

-- core.flowEnvironments.copy
INSERT INTO wv_role_permissions (app_id, role_code, permission_key, granted_by, granted_at)
SELECT r.app_id, r.role_code, 'core.flowEnvironments.copy', 'migration', now()
  FROM wv_roles r
 WHERE r.role_code IN ('admin')
ON CONFLICT (app_id, role_code, permission_key) DO NOTHING;
