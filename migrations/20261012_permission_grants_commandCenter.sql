-- requires-feature: commandCenter
-- Migration: 20261012_permission_grants_commandCenter.sql
--
-- Written by `pnpm wayvo grants:new` from the permissions' defaultRoles. Each grant joins wv_roles,
-- so a role this database does not have is skipped. Runs once per database (ON CONFLICT DO
-- NOTHING): a grant an administrator removes later stays removed. It only adds grants; removing
-- a default is a hand-written migration.
--
-- Gated like the migration that creates its roles: it runs when commandCenter is turned on.

-- core.compliance.export
INSERT INTO wv_role_permissions (app_id, role_code, permission_key, granted_by, granted_at)
SELECT r.app_id, r.role_code, 'core.compliance.export', 'migration', now()
  FROM wv_roles r
 WHERE r.role_code IN ('compliance')
ON CONFLICT (app_id, role_code, permission_key) DO NOTHING;

-- core.workflowApprovals.view
INSERT INTO wv_role_permissions (app_id, role_code, permission_key, granted_by, granted_at)
SELECT r.app_id, r.role_code, 'core.workflowApprovals.view', 'migration', now()
  FROM wv_roles r
 WHERE r.role_code IN ('compliance')
ON CONFLICT (app_id, role_code, permission_key) DO NOTHING;

-- core.workflowApprovals.export
INSERT INTO wv_role_permissions (app_id, role_code, permission_key, granted_by, granted_at)
SELECT r.app_id, r.role_code, 'core.workflowApprovals.export', 'migration', now()
  FROM wv_roles r
 WHERE r.role_code IN ('compliance')
ON CONFLICT (app_id, role_code, permission_key) DO NOTHING;

-- core.ccAudit.view
INSERT INTO wv_role_permissions (app_id, role_code, permission_key, granted_by, granted_at)
SELECT r.app_id, r.role_code, 'core.ccAudit.view', 'migration', now()
  FROM wv_roles r
 WHERE r.role_code IN ('compliance')
ON CONFLICT (app_id, role_code, permission_key) DO NOTHING;

-- core.ccAudit.export
INSERT INTO wv_role_permissions (app_id, role_code, permission_key, granted_by, granted_at)
SELECT r.app_id, r.role_code, 'core.ccAudit.export', 'migration', now()
  FROM wv_roles r
 WHERE r.role_code IN ('compliance')
ON CONFLICT (app_id, role_code, permission_key) DO NOTHING;
