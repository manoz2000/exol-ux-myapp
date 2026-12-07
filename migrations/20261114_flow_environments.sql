-- Migration: 20261114_flow_environments.sql
-- requires-feature: flow
--
-- Flow environments: DEV, UAT and PROD flows in one Flow deployment
-- (docs/superpowers/plans/2026-11-13-flow-environments.md, D2, D4 and D6). Additive only.
--
-- The environments themselves are declared in config (flow.environments). The database stores one
-- thing: which environment a CONNECTION belongs to. A stream's environment is its source
-- connection's, and a run's, a mapping's and an error's are their stream's; nothing stores a copy.

-- 1. The environment label, on the connection and only there.
ALTER TABLE wv_flow_connection
  ADD COLUMN environment varchar(32) NULL;

ALTER TABLE wv_flow_connection
  ADD CONSTRAINT wv_flow_connection_ck_environment
  CHECK (environment IS NULL OR environment ~ '^[A-Z][A-Z0-9_-]{0,31}$');

COMMENT ON COLUMN wv_flow_connection.environment IS
  'Code of the Flow environment (flow.environments in config) this connection belongs to, e.g. DEV or PROD. NULL on connections created before environments were configured. Set once (NULL to a code) and never changed afterwards. While environments are configured, a NULL or unknown code makes the connection restricted: it cannot run and needs the production permissions.';

-- 2. Copy down: a stream that reads one environment and writes a lower, non-production one.
ALTER TABLE wv_flow_stream
  ADD COLUMN cross_environment_copy boolean NOT NULL DEFAULT false;

COMMENT ON COLUMN wv_flow_stream.cross_environment_copy IS
  'Explicit opt-in: this stream copies data from its source connection''s environment into a LOWER, non-production environment (its target connection''s). Without it a stream''s source and target must be in one environment. Saving it needs core.flowEnvironments.copy. Meaningless for target_kind = staging, which wv_flow_stream_ck_cross_environment_copy refuses.';

-- Only a connection target can be in another environment. The same shape, and the same reasoning,
-- as wv_flow_stream_ck_alter_target_table: the application check answers the person in a sentence,
-- and the constraint answers every other door.
ALTER TABLE wv_flow_stream
  ADD CONSTRAINT wv_flow_stream_ck_cross_environment_copy
  CHECK (cross_environment_copy = false OR target_kind = 'connection_target');

-- 3. Lineage: a stable id shared by a stream and every successor Duplicate creates from it, so
--    promotion never has to repoint a parent pointer.
--
--    lineage_id is NULLABLE, and NULL means "this stream's lineage is its own id". During a rolling
--    upgrade an instance still on the previous build inserts streams without naming the column, so
--    NOT NULL (with no default) would fail every stream it creates from the moment the first
--    upgraded instance migrates, even with no environments configured. A default cannot express
--    "its own id", and a random one would be wrong. So every READER uses
--    COALESCE(lineage_id, id); this build still writes lineage_id = id on insert (FlowStreamsDS,
--    and each raw insert), and a duplicate copies its predecessor's lineage.
ALTER TABLE wv_flow_stream
  ADD COLUMN lineage_id uuid NULL,
  ADD COLUMN promoted_from_lineage_id uuid NULL;

UPDATE wv_flow_stream SET lineage_id = id WHERE lineage_id IS NULL;

COMMENT ON COLUMN wv_flow_stream.lineage_id IS
  'Stable identity of a stream across Duplicate: a fresh stream''s lineage is its own id, and a duplicate inherits its predecessor''s. NULL means the stream''s own id (a row inserted by a build that predates the column), so always read COALESCE(lineage_id, id). Never rewritten once set.';

COMMENT ON COLUMN wv_flow_stream.promoted_from_lineage_id IS
  'For a stream created by promotion from another environment: the lineage (COALESCE(lineage_id, id)) of the stream it was promoted from. A duplicate inherits it. NULL for a stream that was not promoted.';

-- On the expression every reader uses, never on the bare column: a predicate on
-- COALESCE(lineage_id, id) cannot use an index on lineage_id.
CREATE INDEX wv_flow_stream_n4 ON wv_flow_stream((COALESCE(lineage_id, id)));

CREATE INDEX wv_flow_stream_n5 ON wv_flow_stream(promoted_from_lineage_id)
  WHERE promoted_from_lineage_id IS NOT NULL;

-- 4. Which exact mapping version a promoted mapping was copied from (drift detection).
ALTER TABLE wv_flow_mapping
  ADD COLUMN promoted_from_mapping_id uuid NULL;

COMMENT ON COLUMN wv_flow_mapping.promoted_from_mapping_id IS
  'For a mapping version created by promotion: the id of the source stream''s mapping row (one version) it was copied from. NULL for a mapping that was not promoted. Not a foreign key: the source mapping may be deleted later.';
