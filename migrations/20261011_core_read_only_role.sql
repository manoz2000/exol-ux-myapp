-- Migration: 20261011_core_read_only_role.sql
--
-- The core role `core_read_only`: every core view permission (core's tree gives it to every `view`
-- through `defaultRolesByAction`), so it opens every core page and sees its data, and changes
-- nothing. A core role (`app_id = 'core'`): effective in every app on the database, read-only on the
-- roles page; its grants are written by the grant migrations. Runs once per database.

INSERT INTO wv_roles(role_code, role_name, description, created_at, created_by,
                     updated_at, updated_by, start_date, app_id)
VALUES (
  'core_read_only',
  'Core Read Only',
  'Opens every core page and sees its data, and changes nothing: holds every core view permission.',
  NOW(), 'system', NOW(), 'system', NOW(), 'core'
)
ON CONFLICT (role_code) DO NOTHING;
