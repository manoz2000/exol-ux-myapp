-- Migration: 20261112_cc_rule_event_database.sql
-- requires-feature: commandCenter
--
-- The database a query ran on, recorded with each rule-application event (docs/plans/multi-database.md,
-- 7.10). NULL is the app's own database, and every row written before this column existed.
--
-- A schema's database can be changed later. This column keeps what was true when the query ran: it is
-- never recomputed from the schema's current setting.

ALTER TABLE cc_rule_application_events
  ADD COLUMN IF NOT EXISTS database_name varchar(63);

COMMENT ON COLUMN cc_rule_application_events.database_name IS
  'The secondary database the query ran on (a name from the databases config block), or NULL for the app''s own database.';
