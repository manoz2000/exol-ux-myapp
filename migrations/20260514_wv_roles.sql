INSERT INTO wv_roles(role_code, role_name, description, created_at, created_by, updated_at,
    updated_by, start_date, app_id)
VALUES
    ('command-center-admin', 'Command Center Admin', 'Command Center administrator role', NOW(),
        'system', NOW(), 'system', NOW(), 'core'),
    ('command-center-user', 'Command Center User', 'Command Center user role', NOW(),
        'system', NOW(), 'system', NOW(), 'core')
ON CONFLICT (role_code) DO NOTHING;
