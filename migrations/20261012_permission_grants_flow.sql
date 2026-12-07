-- requires-feature: flow
-- Migration: 20261012_permission_grants_flow.sql
--
-- Written by `pnpm wayvo grants:new` from the permissions' defaultRoles. Each grant joins wv_roles,
-- so a role this database does not have is skipped. Runs once per database (ON CONFLICT DO
-- NOTHING): a grant an administrator removes later stays removed. It only adds grants; removing
-- a default is a hand-written migration.
--
-- Gated like the migration that creates its roles: it runs when flow is turned on.

-- core.flow.view
INSERT INTO wv_role_permissions (app_id, role_code, permission_key, granted_by, granted_at)
SELECT r.app_id, r.role_code, 'core.flow.view', 'migration', now()
  FROM wv_roles r
 WHERE r.role_code IN ('flow_admin')
ON CONFLICT (app_id, role_code, permission_key) DO NOTHING;

-- core.flow.manage
INSERT INTO wv_role_permissions (app_id, role_code, permission_key, granted_by, granted_at)
SELECT r.app_id, r.role_code, 'core.flow.manage', 'migration', now()
  FROM wv_roles r
 WHERE r.role_code IN ('flow_admin')
ON CONFLICT (app_id, role_code, permission_key) DO NOTHING;

-- core.flow.run
INSERT INTO wv_role_permissions (app_id, role_code, permission_key, granted_by, granted_at)
SELECT r.app_id, r.role_code, 'core.flow.run', 'migration', now()
  FROM wv_roles r
 WHERE r.role_code IN ('flow_admin')
ON CONFLICT (app_id, role_code, permission_key) DO NOTHING;
