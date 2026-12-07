-- Migration: feature_flags
-- Release feature flags (docs/superpowers/specs/2026-09-18-release-feature-flags-design.md).
--
-- Always on: NO "requires-feature" header. Purely additive, and code older than this migration
-- never reads the table, so it is safe to apply on a shared schema before every app has bumped core.
--
-- Consumer apps: COPY this file byte-for-byte into your migrations/ directory. runMigrations exits
-- on a checksum mismatch, and on a shared schema one differing byte stops every other app booting.
-- Never retype it and never edit it after release.
--
-- One row per registered flag per app. The rows are created at boot by syncFlagsAtStartup, which
-- projects the code registry (defineFlag) into this table the way syncMetricsAtStartup does for
-- wv_metrics: description / owner / remove_by / default_value / active come from CODE and are
-- overwritten on every boot. enabled / roles / users are the admin's and are never touched by it.

CREATE TABLE IF NOT EXISTS wv_feature_flags (
    id uuid PRIMARY KEY,
    app_id varchar(128) NOT NULL,
    flag_key varchar(128) NOT NULL,
    -- NULL = nobody has decided: the flag follows its default. true/false = an admin's decision.
    enabled boolean,
    roles text[] NOT NULL DEFAULT '{}',
    users text[] NOT NULL DEFAULT '{}',
    description text NOT NULL DEFAULT '',
    owner varchar(128) NOT NULL DEFAULT '',
    -- YYYY-MM-DD, as written in defineFlag. Text, so it sorts correctly and has no time zone.
    remove_by varchar(10) NOT NULL DEFAULT '',
    default_value boolean NOT NULL DEFAULT false,
    -- false = the flag is no longer declared in this app's code. Display only; never evaluated.
    active boolean NOT NULL DEFAULT true,
    created_at timestamptz NOT NULL DEFAULT now(),
    created_by varchar(128) NOT NULL,
    updated_at timestamptz NOT NULL DEFAULT now(),
    updated_by varchar(128) NOT NULL
);

CREATE UNIQUE INDEX IF NOT EXISTS wv_feature_flags_u1 ON wv_feature_flags(app_id, flag_key);
