-- Migration: 20261009_scim_mapping_suspension.sql
-- requires-feature: scim
--
-- SCIM group -> role mappings can be suspended (spec 2026-10-09-core-roles-grants-in-migrations-design.md
-- §5). A mapping whose role has become privileged is suspended the first time SCIM uses it, instead
-- of refused: SCIM adds no members through it, removals still work, and an audit event names it.
-- `suspended_reason` says why, for the admin page.
--
-- Gated on SCIM because wv_scim_group_roles only exists once SCIM has been enabled. Additive and
-- re-runnable.

ALTER TABLE wv_scim_group_roles
    ADD COLUMN IF NOT EXISTS suspended_at timestamptz,
    ADD COLUMN IF NOT EXISTS suspended_reason text;
