-- Migration: 20260822_drop_random_uuid_defaults_cc.sql
-- requires-feature: commandCenter
--
-- Command Center half of 20260822_drop_random_uuid_defaults.sql — see that file for the rationale.

ALTER TABLE cc_rule_application_events ALTER COLUMN event_id DROP DEFAULT;
