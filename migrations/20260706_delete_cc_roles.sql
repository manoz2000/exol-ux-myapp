DELETE FROM wv_roles
WHERE app_id = 'core'
    AND role_code IN ('command-center-user', 'command-center-admin','compliance');
