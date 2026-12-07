-- Migration: 20260822_drop_random_uuid_defaults_flow.sql
-- requires-feature: flow
--
-- Flow half of 20260822_drop_random_uuid_defaults.sql — see that file for the rationale.

ALTER TABLE wv_flow_connection ALTER COLUMN id DROP DEFAULT;
ALTER TABLE wv_flow_stream ALTER COLUMN id DROP DEFAULT;
ALTER TABLE wv_flow_mapping ALTER COLUMN id DROP DEFAULT;
ALTER TABLE wv_flow_run ALTER COLUMN id DROP DEFAULT;
