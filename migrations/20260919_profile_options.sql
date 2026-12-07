-- Migration: profile_options
-- Profile options (docs/superpowers/specs/2026-09-19-profile-options-design.md).
--
-- Always on: NO "requires-feature" header. Purely additive, and code older than this migration
-- never reads these tables, so it is safe to apply on a shared schema before every app has bumped core.
--
-- Consumer apps: COPY this file byte-for-byte into your migrations/ directory. runMigrations exits
-- on a checksum mismatch, and on a shared schema one differing byte stops every other app booting.
-- Never retype it and never edit it after release.

-- The catalogue: one row per registered option per deploying app, projected from code at boot by
-- syncProfileOptionsAtStartup. Everything except the WHO columns is owned by CODE.
CREATE TABLE IF NOT EXISTS wv_profile_options (
    id uuid PRIMARY KEY,
    -- Always the deploying app, never 'core', even for core.* options: two apps on different core
    -- versions must never fight over one definition row.
    app_id varchar(128) NOT NULL,
    option_key varchar(128) NOT NULL,
    description text NOT NULL DEFAULT '',
    value_type varchar(16) NOT NULL,
    -- SQL NULL = the code default is null.
    default_value jsonb,
    levels text[] NOT NULL DEFAULT '{}',
    user_editable boolean NOT NULL DEFAULT false,
    client_visible boolean NOT NULL DEFAULT false,
    -- min / max / maxLength / options, for display only.
    constraints jsonb NOT NULL DEFAULT '{}',
    -- false = the option is no longer declared in this app's code. Its values are kept.
    active boolean NOT NULL DEFAULT true,
    created_at timestamptz NOT NULL DEFAULT now(),
    created_by varchar(128) NOT NULL,
    updated_at timestamptz NOT NULL DEFAULT now(),
    updated_by varchar(128) NOT NULL
);

CREATE UNIQUE INDEX IF NOT EXISTS wv_profile_options_u1 ON wv_profile_options(app_id, option_key);

-- Values: owned by admins and users. Never written by the boot sync.
CREATE TABLE IF NOT EXISTS wv_profile_option_values (
    id uuid PRIMARY KEY,
    -- 'core' for a site row and for a user row of a core.* option; the deploying app otherwise.
    app_id varchar(128) NOT NULL,
    option_key varchar(128) NOT NULL,
    -- Text, not an enum: app-defined levels (spec §14) need no DDL.
    level varchar(32) NOT NULL,
    -- '' for site and app, the role code for role, the user name for user.
    level_value varchar(128) NOT NULL DEFAULT '',
    -- SQL NULL = unset. A set value is never JSON null.
    value jsonb,
    -- Role rows only; lowest wins.
    rank integer,
    created_at timestamptz NOT NULL DEFAULT now(),
    created_by varchar(128) NOT NULL,
    updated_at timestamptz NOT NULL DEFAULT now(),
    updated_by varchar(128) NOT NULL
);

CREATE UNIQUE INDEX IF NOT EXISTS wv_profile_option_values_u1
    ON wv_profile_option_values(app_id, option_key, level, level_value);

-- Serves the session load: one user's rows.
CREATE INDEX IF NOT EXISTS wv_profile_option_values_n1
    ON wv_profile_option_values(level_value, app_id) WHERE level = 'user';

INSERT INTO wv_roles(role_code, role_name, description, created_at, created_by, updated_at,
    updated_by, start_date, app_id)
VALUES ('profile_admin', 'Profile Options Admin', 'Sets profile option values at site, app, role and user level.',
    NOW(), 'system', NOW(), 'system', NOW(), 'core')
ON CONFLICT (role_code) DO NOTHING;
