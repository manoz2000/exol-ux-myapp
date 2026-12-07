-- Migration: 20260319_command_center.sql
-- requires-feature: commandCenter
-- Command Center — the complete cc_* schema, in one file.
--
-- This is the consolidation of the thirteen migrations Command Center accumulated between
-- 2026-03-20 and 2026-07-08. Those migrations were never owned by core: each consuming app kept
-- its own copy, and the copies drifted. demo carried a base plus a separate `cc_domains_chat_ui`
-- migration; metro-one-cc folded those same columns into its base file instead, so its base was
-- byte-different; exol-oms never received either `cc_retrieval_settings` migration; metro-one-cop
-- received ONLY those two, leaving an orphan `cc_retrieval_settings` table and no other CC schema;
-- company-brain received only the base file and none of the twelve follow-ups.
--
-- The two full paths were verified to converge before this file was written: replaying demo's
-- sequence and metro-one-cc's sequence into separate schemas produced identical results — 229
-- columns, 57 indexes, 31 constraints. This file was then generated from that verified schema, so
-- it reproduces it by construction rather than by hand-merging.
--
-- ---------------------------------------------------------------------------
-- Why every statement is guarded
-- ---------------------------------------------------------------------------
--
-- Unlike a normal migration, this one runs against databases in five different states, and it must
-- reach the same end state from all of them. `CREATE TABLE IF NOT EXISTS` alone is NOT sufficient:
-- on company-brain the table already exists with FEWER columns, so the CREATE is skipped and the
-- missing columns would never appear. Every table therefore gets three passes:
--
--   1. CREATE TABLE IF NOT EXISTS      — fresh databases
--   2. ADD COLUMN IF NOT EXISTS (all)  — partially-migrated databases
--   3. a guarded SET NOT NULL          — converges nullability without failing on existing rows
--
-- Indexes use IF NOT EXISTS. Constraints are wrapped in DO blocks that check pg_constraint first,
-- because Postgres has no ADD CONSTRAINT IF NOT EXISTS.
--
-- Verified by applying this file TWICE into each of four starting states (fresh, base-only,
-- exol-oms, fully-migrated) and diffing every column, index and constraint against the replayed
-- original. Re-running it is a no-op.
--
-- ---------------------------------------------------------------------------
-- Scope: cc_* only
-- ---------------------------------------------------------------------------
--
-- The original base migration also did `ALTER TABLE wv_chat ADD COLUMN domain_id`, and
-- `cc_phase2_proposal_columns` added `wv_chat_vote.feedback_text`. Both are deliberately NOT here.
-- A feature-gated migration runs out of chronological order — it applies whenever the flag is
-- first turned on — so it may only touch its own objects. Altering a core platform table from a
-- gated file would mean `wv_chat` gains a column at an unpredictable future date, against whatever
-- shape `wv_chat` has by then. Those two ALTERs live in the ungated companion migration instead.
--
-- Demo-specific seed data (cc_domain_seed, masimo_demo_memories_kb, masimo_demo_skills) is also
-- out of scope; it stays in demo as its own migrations.
--
-- ---------------------------------------------------------------------------
-- Why this file is dated 2026-03-19, earlier than the migrations it replaces
-- ---------------------------------------------------------------------------
--
-- Migrations are applied in filename order. demo's CC seed migrations are dated 2026-03-21 and
-- `INSERT INTO cc_domains` / `cc_skills` / `cc_memories` with no ON CONFLICT, so on a FRESH database
-- they must run after this schema exists — and a later date here would put them first and fail the
-- install with "relation cc_domains does not exist". Re-dating the seeds instead is not an option:
-- without ON CONFLICT they are not re-runnable, and renaming a migration changes the name recorded
-- in wv_migrations, so every existing demo database would run them a second time and duplicate the
-- seed rows.
--
-- Sorting early is harmless. This file touches only cc_ objects, so nothing it depends on can sort
-- after it. And on a database that already has Command Center the sort position is irrelevant: the
-- file is not yet recorded in wv_migrations, so it runs wherever it falls, and it is idempotent.

CREATE TABLE IF NOT EXISTS cc_business_rules (
  rule_id uuid NOT NULL,
  domain_id uuid NOT NULL,
  schema_id uuid,
  scope character varying(16) DEFAULT 'global'::character varying NOT NULL,
  scope_target character varying(256),
  term character varying(256) NOT NULL,
  definition text NOT NULL,
  sql_expression text,
  synonyms text[] DEFAULT '{}'::text[] NOT NULL,
  priority integer DEFAULT 100 NOT NULL,
  status character varying(16) DEFAULT 'approved'::character varying NOT NULL,
  source character varying(32) DEFAULT 'admin'::character varying NOT NULL,
  embedding vector(768),
  usage_count integer DEFAULT 0 NOT NULL,
  last_used_at timestamp with time zone,
  is_active boolean DEFAULT true NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  created_by character varying(128) NOT NULL,
  updated_at timestamp with time zone DEFAULT now() NOT NULL,
  updated_by character varying(128) NOT NULL,
  proposed_by character varying(128),
  proposed_at timestamp with time zone,
  approved_by character varying(128),
  approved_at timestamp with time zone,
  rejected_reason text,
  origin_chat_id uuid,
  origin_message_id uuid,
  origin_failed_sql text,
  test_question text,
  test_expected_sql text,
  predicate_columns text[]
);
ALTER TABLE cc_business_rules ADD COLUMN IF NOT EXISTS rule_id uuid;
ALTER TABLE cc_business_rules ADD COLUMN IF NOT EXISTS domain_id uuid;
ALTER TABLE cc_business_rules ADD COLUMN IF NOT EXISTS schema_id uuid;
ALTER TABLE cc_business_rules ADD COLUMN IF NOT EXISTS scope character varying(16) DEFAULT 'global'::character varying;
ALTER TABLE cc_business_rules ADD COLUMN IF NOT EXISTS scope_target character varying(256);
ALTER TABLE cc_business_rules ADD COLUMN IF NOT EXISTS term character varying(256);
ALTER TABLE cc_business_rules ADD COLUMN IF NOT EXISTS definition text;
ALTER TABLE cc_business_rules ADD COLUMN IF NOT EXISTS sql_expression text;
ALTER TABLE cc_business_rules ADD COLUMN IF NOT EXISTS synonyms text[] DEFAULT '{}'::text[];
ALTER TABLE cc_business_rules ADD COLUMN IF NOT EXISTS priority integer DEFAULT 100;
ALTER TABLE cc_business_rules ADD COLUMN IF NOT EXISTS status character varying(16) DEFAULT 'approved'::character varying;
ALTER TABLE cc_business_rules ADD COLUMN IF NOT EXISTS source character varying(32) DEFAULT 'admin'::character varying;
ALTER TABLE cc_business_rules ADD COLUMN IF NOT EXISTS embedding vector(768);
ALTER TABLE cc_business_rules ADD COLUMN IF NOT EXISTS usage_count integer DEFAULT 0;
ALTER TABLE cc_business_rules ADD COLUMN IF NOT EXISTS last_used_at timestamp with time zone;
ALTER TABLE cc_business_rules ADD COLUMN IF NOT EXISTS is_active boolean DEFAULT true;
ALTER TABLE cc_business_rules ADD COLUMN IF NOT EXISTS created_at timestamp with time zone DEFAULT now();
ALTER TABLE cc_business_rules ADD COLUMN IF NOT EXISTS created_by character varying(128);
ALTER TABLE cc_business_rules ADD COLUMN IF NOT EXISTS updated_at timestamp with time zone DEFAULT now();
ALTER TABLE cc_business_rules ADD COLUMN IF NOT EXISTS updated_by character varying(128);
ALTER TABLE cc_business_rules ADD COLUMN IF NOT EXISTS proposed_by character varying(128);
ALTER TABLE cc_business_rules ADD COLUMN IF NOT EXISTS proposed_at timestamp with time zone;
ALTER TABLE cc_business_rules ADD COLUMN IF NOT EXISTS approved_by character varying(128);
ALTER TABLE cc_business_rules ADD COLUMN IF NOT EXISTS approved_at timestamp with time zone;
ALTER TABLE cc_business_rules ADD COLUMN IF NOT EXISTS rejected_reason text;
ALTER TABLE cc_business_rules ADD COLUMN IF NOT EXISTS origin_chat_id uuid;
ALTER TABLE cc_business_rules ADD COLUMN IF NOT EXISTS origin_message_id uuid;
ALTER TABLE cc_business_rules ADD COLUMN IF NOT EXISTS origin_failed_sql text;
ALTER TABLE cc_business_rules ADD COLUMN IF NOT EXISTS test_question text;
ALTER TABLE cc_business_rules ADD COLUMN IF NOT EXISTS test_expected_sql text;
ALTER TABLE cc_business_rules ADD COLUMN IF NOT EXISTS predicate_columns text[];
DO $$
DECLARE col text;
BEGIN
  FOREACH col IN ARRAY ARRAY['rule_id', 'domain_id', 'scope', 'term', 'definition', 'synonyms', 'priority', 'status', 'source', 'usage_count', 'is_active', 'created_at', 'created_by', 'updated_at', 'updated_by'] LOOP
    IF NOT EXISTS (SELECT 1 FROM cc_business_rules WHERE to_jsonb(cc_business_rules.*)->>col IS NULL) THEN
      EXECUTE format('ALTER TABLE cc_business_rules ALTER COLUMN %I SET NOT NULL', col);
    END IF;
  END LOOP;
END $$;

CREATE TABLE IF NOT EXISTS cc_dashboard_widgets (
  widget_id uuid NOT NULL,
  dashboard_id uuid NOT NULL,
  title character varying(256) NOT NULL,
  widget_type character varying(32) NOT NULL,
  tool_name character varying(128),
  tool_params jsonb DEFAULT '{}'::jsonb NOT NULL,
  snapshot jsonb DEFAULT '{}'::jsonb NOT NULL,
  snapshot_at timestamp with time zone,
  chat_id uuid,
  chat_message_id uuid,
  refresh_interval character varying(32),
  refresh_status character varying(32) DEFAULT 'active'::character varying NOT NULL,
  last_refreshed_at timestamp with time zone,
  next_refresh_at timestamp with time zone,
  refreshes_since_view integer DEFAULT 0 NOT NULL,
  last_viewed_at timestamp with time zone,
  created_at timestamp with time zone NOT NULL,
  created_by character varying(128) NOT NULL,
  updated_at timestamp with time zone NOT NULL,
  updated_by character varying(128) NOT NULL
);
ALTER TABLE cc_dashboard_widgets ADD COLUMN IF NOT EXISTS widget_id uuid;
ALTER TABLE cc_dashboard_widgets ADD COLUMN IF NOT EXISTS dashboard_id uuid;
ALTER TABLE cc_dashboard_widgets ADD COLUMN IF NOT EXISTS title character varying(256);
ALTER TABLE cc_dashboard_widgets ADD COLUMN IF NOT EXISTS widget_type character varying(32);
ALTER TABLE cc_dashboard_widgets ADD COLUMN IF NOT EXISTS tool_name character varying(128);
ALTER TABLE cc_dashboard_widgets ADD COLUMN IF NOT EXISTS tool_params jsonb DEFAULT '{}'::jsonb;
ALTER TABLE cc_dashboard_widgets ADD COLUMN IF NOT EXISTS snapshot jsonb DEFAULT '{}'::jsonb;
ALTER TABLE cc_dashboard_widgets ADD COLUMN IF NOT EXISTS snapshot_at timestamp with time zone;
ALTER TABLE cc_dashboard_widgets ADD COLUMN IF NOT EXISTS chat_id uuid;
ALTER TABLE cc_dashboard_widgets ADD COLUMN IF NOT EXISTS chat_message_id uuid;
ALTER TABLE cc_dashboard_widgets ADD COLUMN IF NOT EXISTS refresh_interval character varying(32);
ALTER TABLE cc_dashboard_widgets ADD COLUMN IF NOT EXISTS refresh_status character varying(32) DEFAULT 'active'::character varying;
ALTER TABLE cc_dashboard_widgets ADD COLUMN IF NOT EXISTS last_refreshed_at timestamp with time zone;
ALTER TABLE cc_dashboard_widgets ADD COLUMN IF NOT EXISTS next_refresh_at timestamp with time zone;
ALTER TABLE cc_dashboard_widgets ADD COLUMN IF NOT EXISTS refreshes_since_view integer DEFAULT 0;
ALTER TABLE cc_dashboard_widgets ADD COLUMN IF NOT EXISTS last_viewed_at timestamp with time zone;
ALTER TABLE cc_dashboard_widgets ADD COLUMN IF NOT EXISTS created_at timestamp with time zone;
ALTER TABLE cc_dashboard_widgets ADD COLUMN IF NOT EXISTS created_by character varying(128);
ALTER TABLE cc_dashboard_widgets ADD COLUMN IF NOT EXISTS updated_at timestamp with time zone;
ALTER TABLE cc_dashboard_widgets ADD COLUMN IF NOT EXISTS updated_by character varying(128);
DO $$
DECLARE col text;
BEGIN
  FOREACH col IN ARRAY ARRAY['widget_id', 'dashboard_id', 'title', 'widget_type', 'tool_params', 'snapshot', 'refresh_status', 'refreshes_since_view', 'created_at', 'created_by', 'updated_at', 'updated_by'] LOOP
    IF NOT EXISTS (SELECT 1 FROM cc_dashboard_widgets WHERE to_jsonb(cc_dashboard_widgets.*)->>col IS NULL) THEN
      EXECUTE format('ALTER TABLE cc_dashboard_widgets ALTER COLUMN %I SET NOT NULL', col);
    END IF;
  END LOOP;
END $$;

CREATE TABLE IF NOT EXISTS cc_dashboards (
  dashboard_id uuid NOT NULL,
  name character varying(256) NOT NULL,
  description text,
  scope character varying(32) DEFAULT 'personal'::character varying NOT NULL,
  scope_ref_id character varying(128) NOT NULL,
  owner_id character varying(128) NOT NULL,
  visibility character varying(32) DEFAULT 'private'::character varying NOT NULL,
  shared_with_users text[] DEFAULT '{}'::text[] NOT NULL,
  shared_with_roles text[] DEFAULT '{}'::text[] NOT NULL,
  is_active boolean DEFAULT true NOT NULL,
  layout jsonb DEFAULT '[]'::jsonb NOT NULL,
  created_at timestamp with time zone NOT NULL,
  created_by character varying(128) NOT NULL,
  updated_at timestamp with time zone NOT NULL,
  updated_by character varying(128) NOT NULL
);
ALTER TABLE cc_dashboards ADD COLUMN IF NOT EXISTS dashboard_id uuid;
ALTER TABLE cc_dashboards ADD COLUMN IF NOT EXISTS name character varying(256);
ALTER TABLE cc_dashboards ADD COLUMN IF NOT EXISTS description text;
ALTER TABLE cc_dashboards ADD COLUMN IF NOT EXISTS scope character varying(32) DEFAULT 'personal'::character varying;
ALTER TABLE cc_dashboards ADD COLUMN IF NOT EXISTS scope_ref_id character varying(128);
ALTER TABLE cc_dashboards ADD COLUMN IF NOT EXISTS owner_id character varying(128);
ALTER TABLE cc_dashboards ADD COLUMN IF NOT EXISTS visibility character varying(32) DEFAULT 'private'::character varying;
ALTER TABLE cc_dashboards ADD COLUMN IF NOT EXISTS shared_with_users text[] DEFAULT '{}'::text[];
ALTER TABLE cc_dashboards ADD COLUMN IF NOT EXISTS shared_with_roles text[] DEFAULT '{}'::text[];
ALTER TABLE cc_dashboards ADD COLUMN IF NOT EXISTS is_active boolean DEFAULT true;
ALTER TABLE cc_dashboards ADD COLUMN IF NOT EXISTS layout jsonb DEFAULT '[]'::jsonb;
ALTER TABLE cc_dashboards ADD COLUMN IF NOT EXISTS created_at timestamp with time zone;
ALTER TABLE cc_dashboards ADD COLUMN IF NOT EXISTS created_by character varying(128);
ALTER TABLE cc_dashboards ADD COLUMN IF NOT EXISTS updated_at timestamp with time zone;
ALTER TABLE cc_dashboards ADD COLUMN IF NOT EXISTS updated_by character varying(128);
DO $$
DECLARE col text;
BEGIN
  FOREACH col IN ARRAY ARRAY['dashboard_id', 'name', 'scope', 'scope_ref_id', 'owner_id', 'visibility', 'shared_with_users', 'shared_with_roles', 'is_active', 'layout', 'created_at', 'created_by', 'updated_at', 'updated_by'] LOOP
    IF NOT EXISTS (SELECT 1 FROM cc_dashboards WHERE to_jsonb(cc_dashboards.*)->>col IS NULL) THEN
      EXECUTE format('ALTER TABLE cc_dashboards ALTER COLUMN %I SET NOT NULL', col);
    END IF;
  END LOOP;
END $$;

CREATE TABLE IF NOT EXISTS cc_domain_schemas (
  schema_id uuid NOT NULL,
  domain_id uuid NOT NULL,
  name character varying(256) NOT NULL,
  description text,
  table_prefix character varying(16),
  tables jsonb DEFAULT '[]'::jsonb NOT NULL,
  views jsonb DEFAULT '[]'::jsonb NOT NULL,
  relationships jsonb DEFAULT '[]'::jsonb NOT NULL,
  query_guidelines text,
  is_active boolean DEFAULT true NOT NULL,
  sort_order integer DEFAULT 0 NOT NULL,
  created_at timestamp with time zone NOT NULL,
  created_by character varying(128) NOT NULL,
  updated_at timestamp with time zone NOT NULL,
  updated_by character varying(128) NOT NULL
);
ALTER TABLE cc_domain_schemas ADD COLUMN IF NOT EXISTS schema_id uuid;
ALTER TABLE cc_domain_schemas ADD COLUMN IF NOT EXISTS domain_id uuid;
ALTER TABLE cc_domain_schemas ADD COLUMN IF NOT EXISTS name character varying(256);
ALTER TABLE cc_domain_schemas ADD COLUMN IF NOT EXISTS description text;
ALTER TABLE cc_domain_schemas ADD COLUMN IF NOT EXISTS table_prefix character varying(16);
ALTER TABLE cc_domain_schemas ADD COLUMN IF NOT EXISTS tables jsonb DEFAULT '[]'::jsonb;
ALTER TABLE cc_domain_schemas ADD COLUMN IF NOT EXISTS views jsonb DEFAULT '[]'::jsonb;
ALTER TABLE cc_domain_schemas ADD COLUMN IF NOT EXISTS relationships jsonb DEFAULT '[]'::jsonb;
ALTER TABLE cc_domain_schemas ADD COLUMN IF NOT EXISTS query_guidelines text;
ALTER TABLE cc_domain_schemas ADD COLUMN IF NOT EXISTS is_active boolean DEFAULT true;
ALTER TABLE cc_domain_schemas ADD COLUMN IF NOT EXISTS sort_order integer DEFAULT 0;
ALTER TABLE cc_domain_schemas ADD COLUMN IF NOT EXISTS created_at timestamp with time zone;
ALTER TABLE cc_domain_schemas ADD COLUMN IF NOT EXISTS created_by character varying(128);
ALTER TABLE cc_domain_schemas ADD COLUMN IF NOT EXISTS updated_at timestamp with time zone;
ALTER TABLE cc_domain_schemas ADD COLUMN IF NOT EXISTS updated_by character varying(128);
DO $$
DECLARE col text;
BEGIN
  FOREACH col IN ARRAY ARRAY['schema_id', 'domain_id', 'name', 'tables', 'views', 'relationships', 'is_active', 'sort_order', 'created_at', 'created_by', 'updated_at', 'updated_by'] LOOP
    IF NOT EXISTS (SELECT 1 FROM cc_domain_schemas WHERE to_jsonb(cc_domain_schemas.*)->>col IS NULL) THEN
      EXECUTE format('ALTER TABLE cc_domain_schemas ALTER COLUMN %I SET NOT NULL', col);
    END IF;
  END LOOP;
END $$;

CREATE TABLE IF NOT EXISTS cc_domains (
  domain_id uuid NOT NULL,
  name character varying(256) NOT NULL,
  slug character varying(64) NOT NULL,
  description text,
  icon character varying(64),
  allowed_roles text[] DEFAULT '{}'::text[] NOT NULL,
  base_prompt text DEFAULT ''::text NOT NULL,
  tool_ids text[] DEFAULT '{}'::text[] NOT NULL,
  is_active boolean DEFAULT true NOT NULL,
  sort_order integer DEFAULT 0 NOT NULL,
  org_id character varying(128),
  created_at timestamp with time zone NOT NULL,
  created_by character varying(128) NOT NULL,
  updated_at timestamp with time zone NOT NULL,
  updated_by character varying(128) NOT NULL,
  chat_greeting_headline text,
  chat_greeting_subline text,
  chat_suggestions jsonb
);
ALTER TABLE cc_domains ADD COLUMN IF NOT EXISTS domain_id uuid;
ALTER TABLE cc_domains ADD COLUMN IF NOT EXISTS name character varying(256);
ALTER TABLE cc_domains ADD COLUMN IF NOT EXISTS slug character varying(64);
ALTER TABLE cc_domains ADD COLUMN IF NOT EXISTS description text;
ALTER TABLE cc_domains ADD COLUMN IF NOT EXISTS icon character varying(64);
ALTER TABLE cc_domains ADD COLUMN IF NOT EXISTS allowed_roles text[] DEFAULT '{}'::text[];
ALTER TABLE cc_domains ADD COLUMN IF NOT EXISTS base_prompt text DEFAULT ''::text;
ALTER TABLE cc_domains ADD COLUMN IF NOT EXISTS tool_ids text[] DEFAULT '{}'::text[];
ALTER TABLE cc_domains ADD COLUMN IF NOT EXISTS is_active boolean DEFAULT true;
ALTER TABLE cc_domains ADD COLUMN IF NOT EXISTS sort_order integer DEFAULT 0;
ALTER TABLE cc_domains ADD COLUMN IF NOT EXISTS org_id character varying(128);
ALTER TABLE cc_domains ADD COLUMN IF NOT EXISTS created_at timestamp with time zone;
ALTER TABLE cc_domains ADD COLUMN IF NOT EXISTS created_by character varying(128);
ALTER TABLE cc_domains ADD COLUMN IF NOT EXISTS updated_at timestamp with time zone;
ALTER TABLE cc_domains ADD COLUMN IF NOT EXISTS updated_by character varying(128);
ALTER TABLE cc_domains ADD COLUMN IF NOT EXISTS chat_greeting_headline text;
ALTER TABLE cc_domains ADD COLUMN IF NOT EXISTS chat_greeting_subline text;
ALTER TABLE cc_domains ADD COLUMN IF NOT EXISTS chat_suggestions jsonb;
DO $$
DECLARE col text;
BEGIN
  FOREACH col IN ARRAY ARRAY['domain_id', 'name', 'slug', 'allowed_roles', 'base_prompt', 'tool_ids', 'is_active', 'sort_order', 'created_at', 'created_by', 'updated_at', 'updated_by'] LOOP
    IF NOT EXISTS (SELECT 1 FROM cc_domains WHERE to_jsonb(cc_domains.*)->>col IS NULL) THEN
      EXECUTE format('ALTER TABLE cc_domains ALTER COLUMN %I SET NOT NULL', col);
    END IF;
  END LOOP;
END $$;

CREATE TABLE IF NOT EXISTS cc_example_queries (
  example_id uuid NOT NULL,
  domain_id uuid NOT NULL,
  schema_id uuid,
  question text NOT NULL,
  sql text NOT NULL,
  status character varying(16) DEFAULT 'approved'::character varying NOT NULL,
  source character varying(32) DEFAULT 'admin'::character varying NOT NULL,
  embedding vector(768),
  usage_count integer DEFAULT 0 NOT NULL,
  last_used_at timestamp with time zone,
  is_active boolean DEFAULT true NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  created_by character varying(128) NOT NULL,
  updated_at timestamp with time zone DEFAULT now() NOT NULL,
  updated_by character varying(128) NOT NULL,
  proposed_by character varying(128),
  proposed_at timestamp with time zone,
  approved_by character varying(128),
  approved_at timestamp with time zone,
  rejected_reason text,
  origin_chat_id uuid,
  origin_message_id uuid,
  origin_failed_sql text
);
ALTER TABLE cc_example_queries ADD COLUMN IF NOT EXISTS example_id uuid;
ALTER TABLE cc_example_queries ADD COLUMN IF NOT EXISTS domain_id uuid;
ALTER TABLE cc_example_queries ADD COLUMN IF NOT EXISTS schema_id uuid;
ALTER TABLE cc_example_queries ADD COLUMN IF NOT EXISTS question text;
ALTER TABLE cc_example_queries ADD COLUMN IF NOT EXISTS sql text;
ALTER TABLE cc_example_queries ADD COLUMN IF NOT EXISTS status character varying(16) DEFAULT 'approved'::character varying;
ALTER TABLE cc_example_queries ADD COLUMN IF NOT EXISTS source character varying(32) DEFAULT 'admin'::character varying;
ALTER TABLE cc_example_queries ADD COLUMN IF NOT EXISTS embedding vector(768);
ALTER TABLE cc_example_queries ADD COLUMN IF NOT EXISTS usage_count integer DEFAULT 0;
ALTER TABLE cc_example_queries ADD COLUMN IF NOT EXISTS last_used_at timestamp with time zone;
ALTER TABLE cc_example_queries ADD COLUMN IF NOT EXISTS is_active boolean DEFAULT true;
ALTER TABLE cc_example_queries ADD COLUMN IF NOT EXISTS created_at timestamp with time zone DEFAULT now();
ALTER TABLE cc_example_queries ADD COLUMN IF NOT EXISTS created_by character varying(128);
ALTER TABLE cc_example_queries ADD COLUMN IF NOT EXISTS updated_at timestamp with time zone DEFAULT now();
ALTER TABLE cc_example_queries ADD COLUMN IF NOT EXISTS updated_by character varying(128);
ALTER TABLE cc_example_queries ADD COLUMN IF NOT EXISTS proposed_by character varying(128);
ALTER TABLE cc_example_queries ADD COLUMN IF NOT EXISTS proposed_at timestamp with time zone;
ALTER TABLE cc_example_queries ADD COLUMN IF NOT EXISTS approved_by character varying(128);
ALTER TABLE cc_example_queries ADD COLUMN IF NOT EXISTS approved_at timestamp with time zone;
ALTER TABLE cc_example_queries ADD COLUMN IF NOT EXISTS rejected_reason text;
ALTER TABLE cc_example_queries ADD COLUMN IF NOT EXISTS origin_chat_id uuid;
ALTER TABLE cc_example_queries ADD COLUMN IF NOT EXISTS origin_message_id uuid;
ALTER TABLE cc_example_queries ADD COLUMN IF NOT EXISTS origin_failed_sql text;
DO $$
DECLARE col text;
BEGIN
  FOREACH col IN ARRAY ARRAY['example_id', 'domain_id', 'question', 'sql', 'status', 'source', 'usage_count', 'is_active', 'created_at', 'created_by', 'updated_at', 'updated_by'] LOOP
    IF NOT EXISTS (SELECT 1 FROM cc_example_queries WHERE to_jsonb(cc_example_queries.*)->>col IS NULL) THEN
      EXECUTE format('ALTER TABLE cc_example_queries ALTER COLUMN %I SET NOT NULL', col);
    END IF;
  END LOOP;
END $$;

CREATE TABLE IF NOT EXISTS cc_kb_chunks (
  chunk_id uuid NOT NULL,
  doc_id uuid NOT NULL,
  kb_id uuid NOT NULL,
  chunk_index integer NOT NULL,
  content text NOT NULL,
  embedding vector(768),
  page_number integer,
  section_title character varying(512),
  metadata jsonb DEFAULT '{}'::jsonb,
  created_at timestamp with time zone NOT NULL,
  created_by character varying(128) NOT NULL,
  updated_at timestamp with time zone NOT NULL,
  updated_by character varying(128) NOT NULL
);
ALTER TABLE cc_kb_chunks ADD COLUMN IF NOT EXISTS chunk_id uuid;
ALTER TABLE cc_kb_chunks ADD COLUMN IF NOT EXISTS doc_id uuid;
ALTER TABLE cc_kb_chunks ADD COLUMN IF NOT EXISTS kb_id uuid;
ALTER TABLE cc_kb_chunks ADD COLUMN IF NOT EXISTS chunk_index integer;
ALTER TABLE cc_kb_chunks ADD COLUMN IF NOT EXISTS content text;
ALTER TABLE cc_kb_chunks ADD COLUMN IF NOT EXISTS embedding vector(768);
ALTER TABLE cc_kb_chunks ADD COLUMN IF NOT EXISTS page_number integer;
ALTER TABLE cc_kb_chunks ADD COLUMN IF NOT EXISTS section_title character varying(512);
ALTER TABLE cc_kb_chunks ADD COLUMN IF NOT EXISTS metadata jsonb DEFAULT '{}'::jsonb;
ALTER TABLE cc_kb_chunks ADD COLUMN IF NOT EXISTS created_at timestamp with time zone;
ALTER TABLE cc_kb_chunks ADD COLUMN IF NOT EXISTS created_by character varying(128);
ALTER TABLE cc_kb_chunks ADD COLUMN IF NOT EXISTS updated_at timestamp with time zone;
ALTER TABLE cc_kb_chunks ADD COLUMN IF NOT EXISTS updated_by character varying(128);
DO $$
DECLARE col text;
BEGIN
  FOREACH col IN ARRAY ARRAY['chunk_id', 'doc_id', 'kb_id', 'chunk_index', 'content', 'created_at', 'created_by', 'updated_at', 'updated_by'] LOOP
    IF NOT EXISTS (SELECT 1 FROM cc_kb_chunks WHERE to_jsonb(cc_kb_chunks.*)->>col IS NULL) THEN
      EXECUTE format('ALTER TABLE cc_kb_chunks ALTER COLUMN %I SET NOT NULL', col);
    END IF;
  END LOOP;
END $$;

CREATE TABLE IF NOT EXISTS cc_kb_documents (
  doc_id uuid NOT NULL,
  kb_id uuid NOT NULL,
  file_name character varying(512) NOT NULL,
  file_type character varying(32) NOT NULL,
  file_size_bytes bigint,
  file_url text,
  page_count integer,
  status character varying(32) DEFAULT 'pending'::character varying NOT NULL,
  error_message text,
  created_at timestamp with time zone NOT NULL,
  created_by character varying(128) NOT NULL,
  updated_at timestamp with time zone NOT NULL,
  updated_by character varying(128) NOT NULL,
  processing_attempt_id uuid,
  processing_lease_until timestamp with time zone,
  processing_attempt_count integer DEFAULT 0 NOT NULL,
  transcribe_job_name text,
  processing_started_at timestamp with time zone
);
ALTER TABLE cc_kb_documents ADD COLUMN IF NOT EXISTS doc_id uuid;
ALTER TABLE cc_kb_documents ADD COLUMN IF NOT EXISTS kb_id uuid;
ALTER TABLE cc_kb_documents ADD COLUMN IF NOT EXISTS file_name character varying(512);
ALTER TABLE cc_kb_documents ADD COLUMN IF NOT EXISTS file_type character varying(32);
ALTER TABLE cc_kb_documents ADD COLUMN IF NOT EXISTS file_size_bytes bigint;
ALTER TABLE cc_kb_documents ADD COLUMN IF NOT EXISTS file_url text;
ALTER TABLE cc_kb_documents ADD COLUMN IF NOT EXISTS page_count integer;
ALTER TABLE cc_kb_documents ADD COLUMN IF NOT EXISTS status character varying(32) DEFAULT 'pending'::character varying;
ALTER TABLE cc_kb_documents ADD COLUMN IF NOT EXISTS error_message text;
ALTER TABLE cc_kb_documents ADD COLUMN IF NOT EXISTS created_at timestamp with time zone;
ALTER TABLE cc_kb_documents ADD COLUMN IF NOT EXISTS created_by character varying(128);
ALTER TABLE cc_kb_documents ADD COLUMN IF NOT EXISTS updated_at timestamp with time zone;
ALTER TABLE cc_kb_documents ADD COLUMN IF NOT EXISTS updated_by character varying(128);
ALTER TABLE cc_kb_documents ADD COLUMN IF NOT EXISTS processing_attempt_id uuid;
ALTER TABLE cc_kb_documents ADD COLUMN IF NOT EXISTS processing_lease_until timestamp with time zone;
ALTER TABLE cc_kb_documents ADD COLUMN IF NOT EXISTS processing_attempt_count integer DEFAULT 0;
ALTER TABLE cc_kb_documents ADD COLUMN IF NOT EXISTS transcribe_job_name text;
ALTER TABLE cc_kb_documents ADD COLUMN IF NOT EXISTS processing_started_at timestamp with time zone;
DO $$
DECLARE col text;
BEGIN
  FOREACH col IN ARRAY ARRAY['doc_id', 'kb_id', 'file_name', 'file_type', 'status', 'created_at', 'created_by', 'updated_at', 'updated_by', 'processing_attempt_count'] LOOP
    IF NOT EXISTS (SELECT 1 FROM cc_kb_documents WHERE to_jsonb(cc_kb_documents.*)->>col IS NULL) THEN
      EXECUTE format('ALTER TABLE cc_kb_documents ALTER COLUMN %I SET NOT NULL', col);
    END IF;
  END LOOP;
END $$;

CREATE TABLE IF NOT EXISTS cc_knowledge_bases (
  kb_id uuid NOT NULL,
  name character varying(256) NOT NULL,
  description text,
  description_embedding vector(768),
  kb_type character varying(32) DEFAULT 'personal'::character varying NOT NULL,
  owner_id character varying(128) NOT NULL,
  org_id character varying(128),
  team_id character varying(128),
  required_roles text[] DEFAULT '{}'::text[] NOT NULL,
  is_active boolean DEFAULT true NOT NULL,
  domain_id uuid,
  created_at timestamp with time zone NOT NULL,
  created_by character varying(128) NOT NULL,
  updated_at timestamp with time zone NOT NULL,
  updated_by character varying(128) NOT NULL
);
ALTER TABLE cc_knowledge_bases ADD COLUMN IF NOT EXISTS kb_id uuid;
ALTER TABLE cc_knowledge_bases ADD COLUMN IF NOT EXISTS name character varying(256);
ALTER TABLE cc_knowledge_bases ADD COLUMN IF NOT EXISTS description text;
ALTER TABLE cc_knowledge_bases ADD COLUMN IF NOT EXISTS description_embedding vector(768);
ALTER TABLE cc_knowledge_bases ADD COLUMN IF NOT EXISTS kb_type character varying(32) DEFAULT 'personal'::character varying;
ALTER TABLE cc_knowledge_bases ADD COLUMN IF NOT EXISTS owner_id character varying(128);
ALTER TABLE cc_knowledge_bases ADD COLUMN IF NOT EXISTS org_id character varying(128);
ALTER TABLE cc_knowledge_bases ADD COLUMN IF NOT EXISTS team_id character varying(128);
ALTER TABLE cc_knowledge_bases ADD COLUMN IF NOT EXISTS required_roles text[] DEFAULT '{}'::text[];
ALTER TABLE cc_knowledge_bases ADD COLUMN IF NOT EXISTS is_active boolean DEFAULT true;
ALTER TABLE cc_knowledge_bases ADD COLUMN IF NOT EXISTS domain_id uuid;
ALTER TABLE cc_knowledge_bases ADD COLUMN IF NOT EXISTS created_at timestamp with time zone;
ALTER TABLE cc_knowledge_bases ADD COLUMN IF NOT EXISTS created_by character varying(128);
ALTER TABLE cc_knowledge_bases ADD COLUMN IF NOT EXISTS updated_at timestamp with time zone;
ALTER TABLE cc_knowledge_bases ADD COLUMN IF NOT EXISTS updated_by character varying(128);
DO $$
DECLARE col text;
BEGIN
  FOREACH col IN ARRAY ARRAY['kb_id', 'name', 'kb_type', 'owner_id', 'required_roles', 'is_active', 'created_at', 'created_by', 'updated_at', 'updated_by'] LOOP
    IF NOT EXISTS (SELECT 1 FROM cc_knowledge_bases WHERE to_jsonb(cc_knowledge_bases.*)->>col IS NULL) THEN
      EXECUTE format('ALTER TABLE cc_knowledge_bases ALTER COLUMN %I SET NOT NULL', col);
    END IF;
  END LOOP;
END $$;

CREATE TABLE IF NOT EXISTS cc_memories (
  memory_id uuid NOT NULL,
  scope character varying(32) NOT NULL,
  scope_ref_id character varying(128),
  content text NOT NULL,
  embedding vector(768),
  category character varying(64),
  tags character varying(64)[] DEFAULT '{}'::character varying[],
  usage_count integer DEFAULT 0 NOT NULL,
  last_used_at timestamp with time zone,
  relevance_score numeric(5,3) DEFAULT 1.0 NOT NULL,
  chat_id uuid,
  chat_message_id uuid,
  expires_at timestamp with time zone,
  domain_id uuid,
  created_at timestamp with time zone NOT NULL,
  created_by character varying(128) NOT NULL,
  updated_at timestamp with time zone NOT NULL,
  updated_by character varying(128) NOT NULL,
  kind character varying(32)
);
ALTER TABLE cc_memories ADD COLUMN IF NOT EXISTS memory_id uuid;
ALTER TABLE cc_memories ADD COLUMN IF NOT EXISTS scope character varying(32);
ALTER TABLE cc_memories ADD COLUMN IF NOT EXISTS scope_ref_id character varying(128);
ALTER TABLE cc_memories ADD COLUMN IF NOT EXISTS content text;
ALTER TABLE cc_memories ADD COLUMN IF NOT EXISTS embedding vector(768);
ALTER TABLE cc_memories ADD COLUMN IF NOT EXISTS category character varying(64);
ALTER TABLE cc_memories ADD COLUMN IF NOT EXISTS tags character varying(64)[] DEFAULT '{}'::character varying[];
ALTER TABLE cc_memories ADD COLUMN IF NOT EXISTS usage_count integer DEFAULT 0;
ALTER TABLE cc_memories ADD COLUMN IF NOT EXISTS last_used_at timestamp with time zone;
ALTER TABLE cc_memories ADD COLUMN IF NOT EXISTS relevance_score numeric(5,3) DEFAULT 1.0;
ALTER TABLE cc_memories ADD COLUMN IF NOT EXISTS chat_id uuid;
ALTER TABLE cc_memories ADD COLUMN IF NOT EXISTS chat_message_id uuid;
ALTER TABLE cc_memories ADD COLUMN IF NOT EXISTS expires_at timestamp with time zone;
ALTER TABLE cc_memories ADD COLUMN IF NOT EXISTS domain_id uuid;
ALTER TABLE cc_memories ADD COLUMN IF NOT EXISTS created_at timestamp with time zone;
ALTER TABLE cc_memories ADD COLUMN IF NOT EXISTS created_by character varying(128);
ALTER TABLE cc_memories ADD COLUMN IF NOT EXISTS updated_at timestamp with time zone;
ALTER TABLE cc_memories ADD COLUMN IF NOT EXISTS updated_by character varying(128);
ALTER TABLE cc_memories ADD COLUMN IF NOT EXISTS kind character varying(32);
DO $$
DECLARE col text;
BEGIN
  FOREACH col IN ARRAY ARRAY['memory_id', 'scope', 'content', 'usage_count', 'relevance_score', 'created_at', 'created_by', 'updated_at', 'updated_by'] LOOP
    IF NOT EXISTS (SELECT 1 FROM cc_memories WHERE to_jsonb(cc_memories.*)->>col IS NULL) THEN
      EXECUTE format('ALTER TABLE cc_memories ALTER COLUMN %I SET NOT NULL', col);
    END IF;
  END LOOP;
END $$;

CREATE TABLE IF NOT EXISTS cc_retrieval_settings (
  settings_id text DEFAULT 'default'::text NOT NULL,
  proposals_max_rules integer DEFAULT 8 NOT NULL,
  proposals_max_examples integer DEFAULT 5 NOT NULL,
  proposals_similarity_threshold numeric(5,4) DEFAULT 0.3 NOT NULL,
  memory_max_per_scope integer DEFAULT 20 NOT NULL,
  memory_similarity_threshold numeric(5,4) DEFAULT 0.7 NOT NULL,
  memory_weight_similarity numeric(5,4) DEFAULT 0.6 NOT NULL,
  memory_weight_recency numeric(5,4) DEFAULT 0.2 NOT NULL,
  memory_weight_usage numeric(5,4) DEFAULT 0.2 NOT NULL,
  chat_temperature numeric(4,3) DEFAULT 0.2 NOT NULL,
  chat_seed integer DEFAULT 42 NOT NULL,
  updated_at timestamp with time zone DEFAULT now() NOT NULL,
  updated_by text,
  kb_similarity_threshold numeric(5,4) DEFAULT 0.5 NOT NULL
);
ALTER TABLE cc_retrieval_settings ADD COLUMN IF NOT EXISTS settings_id text DEFAULT 'default'::text;
ALTER TABLE cc_retrieval_settings ADD COLUMN IF NOT EXISTS proposals_max_rules integer DEFAULT 8;
ALTER TABLE cc_retrieval_settings ADD COLUMN IF NOT EXISTS proposals_max_examples integer DEFAULT 5;
ALTER TABLE cc_retrieval_settings ADD COLUMN IF NOT EXISTS proposals_similarity_threshold numeric(5,4) DEFAULT 0.3;
ALTER TABLE cc_retrieval_settings ADD COLUMN IF NOT EXISTS memory_max_per_scope integer DEFAULT 20;
ALTER TABLE cc_retrieval_settings ADD COLUMN IF NOT EXISTS memory_similarity_threshold numeric(5,4) DEFAULT 0.7;
ALTER TABLE cc_retrieval_settings ADD COLUMN IF NOT EXISTS memory_weight_similarity numeric(5,4) DEFAULT 0.6;
ALTER TABLE cc_retrieval_settings ADD COLUMN IF NOT EXISTS memory_weight_recency numeric(5,4) DEFAULT 0.2;
ALTER TABLE cc_retrieval_settings ADD COLUMN IF NOT EXISTS memory_weight_usage numeric(5,4) DEFAULT 0.2;
ALTER TABLE cc_retrieval_settings ADD COLUMN IF NOT EXISTS chat_temperature numeric(4,3) DEFAULT 0.2;
ALTER TABLE cc_retrieval_settings ADD COLUMN IF NOT EXISTS chat_seed integer DEFAULT 42;
ALTER TABLE cc_retrieval_settings ADD COLUMN IF NOT EXISTS updated_at timestamp with time zone DEFAULT now();
ALTER TABLE cc_retrieval_settings ADD COLUMN IF NOT EXISTS updated_by text;
ALTER TABLE cc_retrieval_settings ADD COLUMN IF NOT EXISTS kb_similarity_threshold numeric(5,4) DEFAULT 0.5;
DO $$
DECLARE col text;
BEGIN
  FOREACH col IN ARRAY ARRAY['settings_id', 'proposals_max_rules', 'proposals_max_examples', 'proposals_similarity_threshold', 'memory_max_per_scope', 'memory_similarity_threshold', 'memory_weight_similarity', 'memory_weight_recency', 'memory_weight_usage', 'chat_temperature', 'chat_seed', 'updated_at', 'kb_similarity_threshold'] LOOP
    IF NOT EXISTS (SELECT 1 FROM cc_retrieval_settings WHERE to_jsonb(cc_retrieval_settings.*)->>col IS NULL) THEN
      EXECUTE format('ALTER TABLE cc_retrieval_settings ALTER COLUMN %I SET NOT NULL', col);
    END IF;
  END LOOP;
END $$;

CREATE TABLE IF NOT EXISTS cc_rule_application_events (
  event_id uuid DEFAULT gen_random_uuid() NOT NULL,
  rule_id uuid NOT NULL,
  chat_id uuid NOT NULL,
  message_id uuid NOT NULL,
  domain_id uuid NOT NULL,
  status_observed text,
  referenced_columns text[],
  user_message text,
  query text,
  ts timestamp with time zone DEFAULT now() NOT NULL,
  status_declared text,
  skip_reason text
);
ALTER TABLE cc_rule_application_events ADD COLUMN IF NOT EXISTS event_id uuid DEFAULT gen_random_uuid();
ALTER TABLE cc_rule_application_events ADD COLUMN IF NOT EXISTS rule_id uuid;
ALTER TABLE cc_rule_application_events ADD COLUMN IF NOT EXISTS chat_id uuid;
ALTER TABLE cc_rule_application_events ADD COLUMN IF NOT EXISTS message_id uuid;
ALTER TABLE cc_rule_application_events ADD COLUMN IF NOT EXISTS domain_id uuid;
ALTER TABLE cc_rule_application_events ADD COLUMN IF NOT EXISTS status_observed text;
ALTER TABLE cc_rule_application_events ADD COLUMN IF NOT EXISTS referenced_columns text[];
ALTER TABLE cc_rule_application_events ADD COLUMN IF NOT EXISTS user_message text;
ALTER TABLE cc_rule_application_events ADD COLUMN IF NOT EXISTS query text;
ALTER TABLE cc_rule_application_events ADD COLUMN IF NOT EXISTS ts timestamp with time zone DEFAULT now();
ALTER TABLE cc_rule_application_events ADD COLUMN IF NOT EXISTS status_declared text;
ALTER TABLE cc_rule_application_events ADD COLUMN IF NOT EXISTS skip_reason text;
DO $$
DECLARE col text;
BEGIN
  FOREACH col IN ARRAY ARRAY['event_id', 'rule_id', 'chat_id', 'message_id', 'domain_id', 'ts'] LOOP
    IF NOT EXISTS (SELECT 1 FROM cc_rule_application_events WHERE to_jsonb(cc_rule_application_events.*)->>col IS NULL) THEN
      EXECUTE format('ALTER TABLE cc_rule_application_events ALTER COLUMN %I SET NOT NULL', col);
    END IF;
  END LOOP;
END $$;

CREATE TABLE IF NOT EXISTS cc_skills (
  skill_id uuid NOT NULL,
  name character varying(256) NOT NULL,
  description text NOT NULL,
  category character varying(64) DEFAULT 'general'::character varying NOT NULL,
  description_embedding vector(768),
  tools jsonb DEFAULT '[]'::jsonb NOT NULL,
  system_prompt text,
  required_roles text[] DEFAULT '{}'::text[] NOT NULL,
  agent_ids text[] DEFAULT '{}'::text[] NOT NULL,
  is_active boolean DEFAULT true NOT NULL,
  domain_id uuid,
  org_id character varying(128),
  created_at timestamp with time zone NOT NULL,
  created_by character varying(128) NOT NULL,
  updated_at timestamp with time zone NOT NULL,
  updated_by character varying(128) NOT NULL
);
ALTER TABLE cc_skills ADD COLUMN IF NOT EXISTS skill_id uuid;
ALTER TABLE cc_skills ADD COLUMN IF NOT EXISTS name character varying(256);
ALTER TABLE cc_skills ADD COLUMN IF NOT EXISTS description text;
ALTER TABLE cc_skills ADD COLUMN IF NOT EXISTS category character varying(64) DEFAULT 'general'::character varying;
ALTER TABLE cc_skills ADD COLUMN IF NOT EXISTS description_embedding vector(768);
ALTER TABLE cc_skills ADD COLUMN IF NOT EXISTS tools jsonb DEFAULT '[]'::jsonb;
ALTER TABLE cc_skills ADD COLUMN IF NOT EXISTS system_prompt text;
ALTER TABLE cc_skills ADD COLUMN IF NOT EXISTS required_roles text[] DEFAULT '{}'::text[];
ALTER TABLE cc_skills ADD COLUMN IF NOT EXISTS agent_ids text[] DEFAULT '{}'::text[];
ALTER TABLE cc_skills ADD COLUMN IF NOT EXISTS is_active boolean DEFAULT true;
ALTER TABLE cc_skills ADD COLUMN IF NOT EXISTS domain_id uuid;
ALTER TABLE cc_skills ADD COLUMN IF NOT EXISTS org_id character varying(128);
ALTER TABLE cc_skills ADD COLUMN IF NOT EXISTS created_at timestamp with time zone;
ALTER TABLE cc_skills ADD COLUMN IF NOT EXISTS created_by character varying(128);
ALTER TABLE cc_skills ADD COLUMN IF NOT EXISTS updated_at timestamp with time zone;
ALTER TABLE cc_skills ADD COLUMN IF NOT EXISTS updated_by character varying(128);
DO $$
DECLARE col text;
BEGIN
  FOREACH col IN ARRAY ARRAY['skill_id', 'name', 'description', 'category', 'tools', 'required_roles', 'agent_ids', 'is_active', 'created_at', 'created_by', 'updated_at', 'updated_by'] LOOP
    IF NOT EXISTS (SELECT 1 FROM cc_skills WHERE to_jsonb(cc_skills.*)->>col IS NULL) THEN
      EXECUTE format('ALTER TABLE cc_skills ALTER COLUMN %I SET NOT NULL', col);
    END IF;
  END LOOP;
END $$;

-- Indexes
CREATE INDEX IF NOT EXISTS cc_business_rules_domain_status_active_idx ON cc_business_rules USING btree (domain_id, status, is_active);
CREATE INDEX IF NOT EXISTS cc_business_rules_embedding_idx ON cc_business_rules USING hnsw (embedding vector_cosine_ops);
CREATE INDEX IF NOT EXISTS cc_business_rules_origin_chat_idx ON cc_business_rules USING btree (origin_chat_id) WHERE (origin_chat_id IS NOT NULL);
CREATE INDEX IF NOT EXISTS cc_business_rules_schema_idx ON cc_business_rules USING btree (schema_id);
CREATE UNIQUE INDEX IF NOT EXISTS cc_business_rules_term_u1 ON cc_business_rules USING btree (domain_id, COALESCE(schema_id, '00000000-0000-0000-0000-000000000000'::uuid), lower((term)::text)) WHERE (is_active = true);
CREATE INDEX IF NOT EXISTS cc_dashboard_widgets_dashboard_idx ON cc_dashboard_widgets USING btree (dashboard_id);
CREATE INDEX IF NOT EXISTS cc_dashboard_widgets_refresh_idx ON cc_dashboard_widgets USING btree (next_refresh_at, refresh_status) WHERE ((refresh_status)::text = 'active'::text);
CREATE INDEX IF NOT EXISTS cc_dashboards_active_idx ON cc_dashboards USING btree (is_active) WHERE (is_active = true);
CREATE INDEX IF NOT EXISTS cc_dashboards_owner_idx ON cc_dashboards USING btree (owner_id);
CREATE INDEX IF NOT EXISTS cc_dashboards_scope_idx ON cc_dashboards USING btree (scope, scope_ref_id);
CREATE INDEX IF NOT EXISTS cc_dashboards_shared_with_idx ON cc_dashboards USING gin (shared_with_users) WHERE (shared_with_users <> '{}'::text[]);
CREATE INDEX IF NOT EXISTS cc_dashboards_visibility_idx ON cc_dashboards USING btree (visibility) WHERE ((visibility)::text <> 'private'::text);
CREATE INDEX IF NOT EXISTS cc_domain_schemas_domain_idx ON cc_domain_schemas USING btree (domain_id);
CREATE INDEX IF NOT EXISTS cc_domains_active_idx ON cc_domains USING btree (is_active) WHERE (is_active = true);
CREATE INDEX IF NOT EXISTS cc_domains_org_idx ON cc_domains USING btree (org_id);
CREATE UNIQUE INDEX IF NOT EXISTS cc_domains_slug_idx ON cc_domains USING btree (slug);
CREATE INDEX IF NOT EXISTS cc_example_queries_domain_status_active_idx ON cc_example_queries USING btree (domain_id, status, is_active);
CREATE INDEX IF NOT EXISTS cc_example_queries_embedding_idx ON cc_example_queries USING hnsw (embedding vector_cosine_ops);
CREATE INDEX IF NOT EXISTS cc_example_queries_origin_chat_idx ON cc_example_queries USING btree (origin_chat_id) WHERE (origin_chat_id IS NOT NULL);
CREATE INDEX IF NOT EXISTS cc_example_queries_schema_idx ON cc_example_queries USING btree (schema_id);
CREATE INDEX IF NOT EXISTS cc_kb_chunks_doc_idx ON cc_kb_chunks USING btree (doc_id);
CREATE INDEX IF NOT EXISTS cc_kb_chunks_kb_idx ON cc_kb_chunks USING btree (kb_id);
CREATE INDEX IF NOT EXISTS cc_kb_documents_kb_idx ON cc_kb_documents USING btree (kb_id);
CREATE INDEX IF NOT EXISTS cc_kb_documents_recovery_idx ON cc_kb_documents USING btree (status, processing_lease_until) WHERE ((status)::text = ANY ((ARRAY['processing'::character varying, 'pending'::character varying])::text[]));
CREATE INDEX IF NOT EXISTS cc_kb_documents_status_idx ON cc_kb_documents USING btree (status);
CREATE INDEX IF NOT EXISTS cc_knowledge_bases_domain_idx ON cc_knowledge_bases USING btree (domain_id);
CREATE INDEX IF NOT EXISTS cc_knowledge_bases_org_idx ON cc_knowledge_bases USING btree (org_id);
CREATE INDEX IF NOT EXISTS cc_knowledge_bases_owner_idx ON cc_knowledge_bases USING btree (owner_id);
CREATE INDEX IF NOT EXISTS cc_knowledge_bases_type_idx ON cc_knowledge_bases USING btree (kb_type);
CREATE INDEX IF NOT EXISTS cc_memories_domain_idx ON cc_memories USING btree (domain_id);
CREATE INDEX IF NOT EXISTS cc_memories_embedding_idx ON cc_memories USING hnsw (embedding vector_cosine_ops) WITH (m='16', ef_construction='64');
CREATE INDEX IF NOT EXISTS cc_memories_kind_idx ON cc_memories USING btree (kind) WHERE (kind IS NOT NULL);
CREATE INDEX IF NOT EXISTS cc_memories_relevance_idx ON cc_memories USING btree (relevance_score DESC, last_used_at DESC NULLS LAST);
CREATE INDEX IF NOT EXISTS cc_memories_scope_idx ON cc_memories USING btree (scope, scope_ref_id);
CREATE INDEX IF NOT EXISTS idx_rae_chat ON cc_rule_application_events USING btree (chat_id, message_id);
CREATE INDEX IF NOT EXISTS idx_rae_declared ON cc_rule_application_events USING btree (status_declared) WHERE (status_declared IS NOT NULL);
CREATE INDEX IF NOT EXISTS idx_rae_domain ON cc_rule_application_events USING btree (domain_id, ts DESC);
CREATE INDEX IF NOT EXISTS idx_rae_rule_ts ON cc_rule_application_events USING btree (rule_id, ts DESC);
CREATE INDEX IF NOT EXISTS cc_skills_active_idx ON cc_skills USING btree (is_active) WHERE (is_active = true);
CREATE INDEX IF NOT EXISTS cc_skills_agent_ids_idx ON cc_skills USING gin (agent_ids);
CREATE INDEX IF NOT EXISTS cc_skills_category_idx ON cc_skills USING btree (category);
CREATE INDEX IF NOT EXISTS cc_skills_domain_idx ON cc_skills USING btree (domain_id);
CREATE INDEX IF NOT EXISTS cc_skills_embedding_idx ON cc_skills USING hnsw (description_embedding vector_cosine_ops) WITH (m='16', ef_construction='64');
CREATE INDEX IF NOT EXISTS cc_skills_org_idx ON cc_skills USING btree (org_id);

-- Constraints (Postgres has no ADD CONSTRAINT IF NOT EXISTS)
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='cc_business_rules_pkey' AND conrelid='cc_business_rules'::regclass) THEN
    ALTER TABLE cc_business_rules ADD CONSTRAINT cc_business_rules_pkey PRIMARY KEY (rule_id);
  END IF;
END $$;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='cc_dashboard_widgets_pkey' AND conrelid='cc_dashboard_widgets'::regclass) THEN
    ALTER TABLE cc_dashboard_widgets ADD CONSTRAINT cc_dashboard_widgets_pkey PRIMARY KEY (widget_id);
  END IF;
END $$;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='cc_dashboards_pkey' AND conrelid='cc_dashboards'::regclass) THEN
    ALTER TABLE cc_dashboards ADD CONSTRAINT cc_dashboards_pkey PRIMARY KEY (dashboard_id);
  END IF;
END $$;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='cc_domain_schemas_pkey' AND conrelid='cc_domain_schemas'::regclass) THEN
    ALTER TABLE cc_domain_schemas ADD CONSTRAINT cc_domain_schemas_pkey PRIMARY KEY (schema_id);
  END IF;
END $$;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='cc_domains_pkey' AND conrelid='cc_domains'::regclass) THEN
    ALTER TABLE cc_domains ADD CONSTRAINT cc_domains_pkey PRIMARY KEY (domain_id);
  END IF;
END $$;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='cc_example_queries_pkey' AND conrelid='cc_example_queries'::regclass) THEN
    ALTER TABLE cc_example_queries ADD CONSTRAINT cc_example_queries_pkey PRIMARY KEY (example_id);
  END IF;
END $$;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='cc_kb_chunks_pkey' AND conrelid='cc_kb_chunks'::regclass) THEN
    ALTER TABLE cc_kb_chunks ADD CONSTRAINT cc_kb_chunks_pkey PRIMARY KEY (chunk_id);
  END IF;
END $$;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='cc_kb_documents_pkey' AND conrelid='cc_kb_documents'::regclass) THEN
    ALTER TABLE cc_kb_documents ADD CONSTRAINT cc_kb_documents_pkey PRIMARY KEY (doc_id);
  END IF;
END $$;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='cc_knowledge_bases_pkey' AND conrelid='cc_knowledge_bases'::regclass) THEN
    ALTER TABLE cc_knowledge_bases ADD CONSTRAINT cc_knowledge_bases_pkey PRIMARY KEY (kb_id);
  END IF;
END $$;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='cc_memories_pkey' AND conrelid='cc_memories'::regclass) THEN
    ALTER TABLE cc_memories ADD CONSTRAINT cc_memories_pkey PRIMARY KEY (memory_id);
  END IF;
END $$;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='cc_retrieval_settings_pkey' AND conrelid='cc_retrieval_settings'::regclass) THEN
    ALTER TABLE cc_retrieval_settings ADD CONSTRAINT cc_retrieval_settings_pkey PRIMARY KEY (settings_id);
  END IF;
END $$;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='cc_rule_application_events_pkey' AND conrelid='cc_rule_application_events'::regclass) THEN
    ALTER TABLE cc_rule_application_events ADD CONSTRAINT cc_rule_application_events_pkey PRIMARY KEY (event_id);
  END IF;
END $$;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='cc_skills_pkey' AND conrelid='cc_skills'::regclass) THEN
    ALTER TABLE cc_skills ADD CONSTRAINT cc_skills_pkey PRIMARY KEY (skill_id);
  END IF;
END $$;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='cc_retrieval_settings_settings_id_check' AND conrelid='cc_retrieval_settings'::regclass) THEN
    ALTER TABLE cc_retrieval_settings ADD CONSTRAINT cc_retrieval_settings_settings_id_check CHECK ((settings_id = 'default'::text));
  END IF;
END $$;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='cc_rule_application_events_skip_reason_check' AND conrelid='cc_rule_application_events'::regclass) THEN
    ALTER TABLE cc_rule_application_events ADD CONSTRAINT cc_rule_application_events_skip_reason_check CHECK (((skip_reason IS NULL) OR (length(skip_reason) >= 8)));
  END IF;
END $$;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='cc_rule_application_events_status_declared_check' AND conrelid='cc_rule_application_events'::regclass) THEN
    ALTER TABLE cc_rule_application_events ADD CONSTRAINT cc_rule_application_events_status_declared_check CHECK (((status_declared IS NULL) OR (status_declared = ANY (ARRAY['applied'::text, 'skipped'::text]))));
  END IF;
END $$;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='cc_rule_application_events_status_observed_check' AND conrelid='cc_rule_application_events'::regclass) THEN
    ALTER TABLE cc_rule_application_events ADD CONSTRAINT cc_rule_application_events_status_observed_check CHECK (((status_observed IS NULL) OR (status_observed = ANY (ARRAY['applied'::text, 'partial'::text, 'not_applied'::text, 'unparseable'::text]))));
  END IF;
END $$;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='cc_business_rules_domain_id_fkey' AND conrelid='cc_business_rules'::regclass) THEN
    ALTER TABLE cc_business_rules ADD CONSTRAINT cc_business_rules_domain_id_fkey FOREIGN KEY (domain_id) REFERENCES cc_domains(domain_id) ON DELETE CASCADE;
  END IF;
END $$;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='cc_business_rules_schema_id_fkey' AND conrelid='cc_business_rules'::regclass) THEN
    ALTER TABLE cc_business_rules ADD CONSTRAINT cc_business_rules_schema_id_fkey FOREIGN KEY (schema_id) REFERENCES cc_domain_schemas(schema_id) ON DELETE SET NULL;
  END IF;
END $$;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='cc_dashboard_widgets_dashboard_id_fkey' AND conrelid='cc_dashboard_widgets'::regclass) THEN
    ALTER TABLE cc_dashboard_widgets ADD CONSTRAINT cc_dashboard_widgets_dashboard_id_fkey FOREIGN KEY (dashboard_id) REFERENCES cc_dashboards(dashboard_id) ON DELETE CASCADE;
  END IF;
END $$;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='cc_domain_schemas_domain_id_fkey' AND conrelid='cc_domain_schemas'::regclass) THEN
    ALTER TABLE cc_domain_schemas ADD CONSTRAINT cc_domain_schemas_domain_id_fkey FOREIGN KEY (domain_id) REFERENCES cc_domains(domain_id) ON DELETE CASCADE;
  END IF;
END $$;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='cc_example_queries_domain_id_fkey' AND conrelid='cc_example_queries'::regclass) THEN
    ALTER TABLE cc_example_queries ADD CONSTRAINT cc_example_queries_domain_id_fkey FOREIGN KEY (domain_id) REFERENCES cc_domains(domain_id) ON DELETE CASCADE;
  END IF;
END $$;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='cc_example_queries_schema_id_fkey' AND conrelid='cc_example_queries'::regclass) THEN
    ALTER TABLE cc_example_queries ADD CONSTRAINT cc_example_queries_schema_id_fkey FOREIGN KEY (schema_id) REFERENCES cc_domain_schemas(schema_id) ON DELETE SET NULL;
  END IF;
END $$;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='cc_kb_chunks_doc_id_fkey' AND conrelid='cc_kb_chunks'::regclass) THEN
    ALTER TABLE cc_kb_chunks ADD CONSTRAINT cc_kb_chunks_doc_id_fkey FOREIGN KEY (doc_id) REFERENCES cc_kb_documents(doc_id) ON DELETE CASCADE;
  END IF;
END $$;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='cc_kb_chunks_kb_id_fkey' AND conrelid='cc_kb_chunks'::regclass) THEN
    ALTER TABLE cc_kb_chunks ADD CONSTRAINT cc_kb_chunks_kb_id_fkey FOREIGN KEY (kb_id) REFERENCES cc_knowledge_bases(kb_id) ON DELETE CASCADE;
  END IF;
END $$;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='cc_kb_documents_kb_id_fkey' AND conrelid='cc_kb_documents'::regclass) THEN
    ALTER TABLE cc_kb_documents ADD CONSTRAINT cc_kb_documents_kb_id_fkey FOREIGN KEY (kb_id) REFERENCES cc_knowledge_bases(kb_id) ON DELETE CASCADE;
  END IF;
END $$;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='cc_knowledge_bases_domain_id_fkey' AND conrelid='cc_knowledge_bases'::regclass) THEN
    ALTER TABLE cc_knowledge_bases ADD CONSTRAINT cc_knowledge_bases_domain_id_fkey FOREIGN KEY (domain_id) REFERENCES cc_domains(domain_id);
  END IF;
END $$;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='cc_memories_domain_id_fkey' AND conrelid='cc_memories'::regclass) THEN
    ALTER TABLE cc_memories ADD CONSTRAINT cc_memories_domain_id_fkey FOREIGN KEY (domain_id) REFERENCES cc_domains(domain_id);
  END IF;
END $$;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='cc_rule_application_events_domain_id_fkey' AND conrelid='cc_rule_application_events'::regclass) THEN
    ALTER TABLE cc_rule_application_events ADD CONSTRAINT cc_rule_application_events_domain_id_fkey FOREIGN KEY (domain_id) REFERENCES cc_domains(domain_id) ON DELETE CASCADE;
  END IF;
END $$;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='cc_rule_application_events_rule_id_fkey' AND conrelid='cc_rule_application_events'::regclass) THEN
    ALTER TABLE cc_rule_application_events ADD CONSTRAINT cc_rule_application_events_rule_id_fkey FOREIGN KEY (rule_id) REFERENCES cc_business_rules(rule_id) ON DELETE CASCADE;
  END IF;
END $$;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='cc_skills_domain_id_fkey' AND conrelid='cc_skills'::regclass) THEN
    ALTER TABLE cc_skills ADD CONSTRAINT cc_skills_domain_id_fkey FOREIGN KEY (domain_id) REFERENCES cc_domains(domain_id);
  END IF;
END $$;

-- ---------------------------------------------------------------------------
-- One-time data migration: JSONB columns -> first-class tables
-- ---------------------------------------------------------------------------
--
-- `20260504_cc_business_rules_and_examples.sql` lifted business definitions and example queries out
-- of two JSONB columns on cc_domain_schemas into cc_business_rules and cc_example_queries, then
-- dropped the columns. A database that never ran it (company-brain, which has only the base file)
-- still holds that data in JSONB, and this file cannot simply drop the columns — that would
-- destroy it. So the lift is replayed here, guarded on the columns still existing.
--
-- The whole block is a no-op on any database that already ran the original: the columns are gone,
-- so the guard is false. Dynamic SQL is used because a static reference to a dropped column would
-- fail to plan.
--
-- Embeddings stay NULL, exactly as in the original — the local embedder cannot run in SQL, and the
-- regenerate*Embeddings server actions populate them.
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.columns
     WHERE table_schema = current_schema()
       AND table_name = 'cc_domain_schemas'
       AND column_name = 'business_definitions'
  ) THEN
    EXECUTE $sql$
      INSERT INTO cc_business_rules (
        rule_id, domain_id, schema_id,
        term, definition, sql_expression, synonyms,
        status, source,
        created_at, created_by, updated_at, updated_by
      )
      SELECT
        gen_random_uuid(), s.domain_id, s.schema_id,
        def->>'term', def->>'definition', def->>'sqlExpression',
        COALESCE(ARRAY(SELECT jsonb_array_elements_text(def->'synonyms')), '{}'::text[]),
        'approved', 'admin',
        s.updated_at, s.updated_by, s.updated_at, s.updated_by
      FROM cc_domain_schemas s,
           jsonb_array_elements(COALESCE(s.business_definitions, '[]'::jsonb)) def
      WHERE def->>'term' IS NOT NULL
        AND def->>'definition' IS NOT NULL
    $sql$;
    EXECUTE 'ALTER TABLE cc_domain_schemas DROP COLUMN IF EXISTS business_definitions';
  END IF;

  IF EXISTS (
    SELECT 1 FROM information_schema.columns
     WHERE table_schema = current_schema()
       AND table_name = 'cc_domain_schemas'
       AND column_name = 'example_queries'
  ) THEN
    EXECUTE $sql$
      INSERT INTO cc_example_queries (
        example_id, domain_id, schema_id,
        question, sql,
        status, source,
        created_at, created_by, updated_at, updated_by
      )
      SELECT
        gen_random_uuid(), s.domain_id, s.schema_id,
        ex->>'question', ex->>'sql',
        'approved', 'admin',
        s.updated_at, s.updated_by, s.updated_at, s.updated_by
      FROM cc_domain_schemas s,
           jsonb_array_elements(COALESCE(s.example_queries, '[]'::jsonb)) ex
      WHERE ex->>'question' IS NOT NULL
        AND ex->>'sql' IS NOT NULL
    $sql$;
    EXECUTE 'ALTER TABLE cc_domain_schemas DROP COLUMN IF EXISTS example_queries';
  END IF;
END $$;

-- ---------------------------------------------------------------------------
-- Seeds and backfills, all self-guarding
-- ---------------------------------------------------------------------------

-- The single settings row (from 20260706_cc_retrieval_settings.sql).
INSERT INTO cc_retrieval_settings (settings_id)
VALUES ('default')
ON CONFLICT (settings_id) DO NOTHING;

-- From 20260524_kb_processing_lease.sql: documents left mid-processing by a node that died before
-- leases existed have no lease, so nothing can ever reclaim them. Expiring the lease immediately
-- makes them claimable. The WHERE clause is what makes this safe to re-run — it only touches rows
-- that still have no lease.
UPDATE cc_kb_documents
   SET processing_lease_until = NOW() - INTERVAL '1 second'
 WHERE status = 'processing'
   AND processing_lease_until IS NULL;
