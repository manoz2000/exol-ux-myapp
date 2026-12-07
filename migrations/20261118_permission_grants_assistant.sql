-- requires-feature: commandCenter
-- Migration: 20261118_permission_grants_assistant.sql
--
-- TEMPLATE: `changeMe` below is the placeholder app id. Replace every `changeMe` in this file with the app's own id
-- (config/default.yml `appId`, APP_ID in src/lib/common/app-id.ts) BEFORE the first boot: an applied migration
-- cannot be edited.
--
-- The template's only app permissions (src/lib/common/permissions.ts): the Assistant page and Ask AI on pages.
--
-- The chat route and the Ask AI button also need core.ccDomains.use. It is NOT granted here: `admin` and `app_admin`
-- are core roles, and a core.* permission on a core role takes effect only when core's own migrations grant it
-- (under an app id the row is inert, and Admin > Permissions lists it as an invalid grant). `admin` holds it from
-- core. Grant it here only to a role the app itself owns (wv_roles.app_id = the app's id).
--
-- Hand-written in the shape `grants:new` writes and reads back (one statement per permission): joins wv_roles so a
-- role this database lacks is skipped, runs once per database (ON CONFLICT DO NOTHING), only ever adds grants.

-- changeMe.assistant.use
INSERT INTO wv_role_permissions (app_id, role_code, permission_key, granted_by, granted_at)
SELECT 'changeMe', r.role_code, 'changeMe.assistant.use', 'migration', now()
  FROM wv_roles r
 WHERE r.role_code IN ('admin', 'app_admin') AND r.app_id IN ('changeMe', 'core')
ON CONFLICT (app_id, role_code, permission_key) DO NOTHING;

-- changeMe.pageAssistant.use
INSERT INTO wv_role_permissions (app_id, role_code, permission_key, granted_by, granted_at)
SELECT 'changeMe', r.role_code, 'changeMe.pageAssistant.use', 'migration', now()
  FROM wv_roles r
 WHERE r.role_code IN ('admin', 'app_admin') AND r.app_id IN ('changeMe', 'core')
ON CONFLICT (app_id, role_code, permission_key) DO NOTHING;
