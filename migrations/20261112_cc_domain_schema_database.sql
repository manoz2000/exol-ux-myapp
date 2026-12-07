-- Migration: 20261112_cc_domain_schema_database.sql
-- requires-feature: commandCenter
--
-- An optional database for each Command Center domain schema (docs/plans/multi-database.md, section 7).
-- NULL means the app's own database. A value is a name from the `databases` config block: the schema's
-- tables and views live in that secondary database, and SQL that reads them runs there.
--
-- The column is inert until `features.commandCenter.secondarySchemas.enabled` is on: with it off, core
-- refuses a non-NULL value when a schema is saved and when a domain is loaded.

ALTER TABLE cc_domain_schemas
  ADD COLUMN IF NOT EXISTS database_name varchar(63);

COMMENT ON COLUMN cc_domain_schemas.database_name IS
  'Name of a secondary database from the databases config block, or NULL for the app''s own database.';
