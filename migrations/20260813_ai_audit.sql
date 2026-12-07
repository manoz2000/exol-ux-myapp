-- Migration: 20260813_ai_audit.sql
-- AI audit tables — wv_ai_invocations and wv_agent_tool_calls, in one file.
--
-- This is the consolidation of the six migrations these tables accumulated between 2026-04-22 and
-- 2026-06-17, plus two platform-table columns lifted out of the Command Center migration (see
-- "Why the chat columns are here" below).
--
-- Deliberately NOT feature-gated. These are `wv_` platform tables, not `cc_` ones: any AI feature
-- that records an invocation writes here, the compliance-export job reads here, and the
-- append-only triggers below are an audit control. Gating them behind `features.commandCenter`
-- would mean a deployment with Command Center off silently loses AI audit logging, and any
-- non-CC AI path that logs an invocation would fail on a missing relation. The Command Center
-- schema is gated; this is not.
--
-- ---------------------------------------------------------------------------
-- Why every statement is guarded
-- ---------------------------------------------------------------------------
--
-- This file replaces six migrations that are already applied on every consuming app, so it runs
-- against databases that already hold these tables — and, in company-brain's case, a database that
-- ran only the FIRST of the six and so has an older, narrower `wv_ai_invocations`. Every table
-- therefore gets three passes:
--
--   1. CREATE TABLE IF NOT EXISTS      — fresh databases
--   2. ADD COLUMN IF NOT EXISTS (all)  — partially-migrated databases (company-brain)
--   3. a guarded SET NOT NULL          — converges nullability without failing on existing rows
--
-- `CREATE TABLE IF NOT EXISTS` alone would NOT be enough: where the table already exists the create
-- is skipped, and the columns the later five migrations added would never appear.
--
-- Indexes use IF NOT EXISTS; constraints are wrapped in DO blocks that check pg_constraint first,
-- because Postgres has no ADD CONSTRAINT IF NOT EXISTS. Verified by applying this file TWICE into
-- each of three starting states (fresh, first-migration-only, fully-migrated) and diffing every
-- column, index and constraint against the replayed original.
--
-- ---------------------------------------------------------------------------
-- Why the chat columns are here
-- ---------------------------------------------------------------------------
--
-- `20260320_command_center*.sql` ended with `ALTER TABLE wv_chat ADD COLUMN domain_id`, and
-- `20260504_cc_phase2_proposal_columns.sql` added `wv_chat_vote.feedback_text`. Both touch core
-- platform tables from what is now a feature-gated migration, and a gated migration applies
-- whenever its flag is first switched on — so `wv_chat` would gain a column at an unpredictable
-- future date, against whatever shape `wv_chat` has by then. They are moved here, ungated, so every
-- deployment gets them at a predictable time and the Command Center file touches only `cc_` objects.

CREATE TABLE IF NOT EXISTS wv_agent_tool_calls (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  app_id character varying(128) DEFAULT 'core'::character varying NOT NULL,
  agent_run_id uuid NOT NULL,
  chat_id uuid NOT NULL,
  message_id uuid,
  tool_call_id character varying(60) NOT NULL,
  tool_name character varying(128) NOT NULL,
  scope character varying(16),
  args jsonb,
  result jsonb,
  status character varying(20) NOT NULL,
  error_message text,
  approval_request_id uuid,
  user_name character varying(128) NOT NULL,
  started_at timestamp with time zone NOT NULL,
  completed_at timestamp with time zone NOT NULL,
  duration_ms integer NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE wv_agent_tool_calls ADD COLUMN IF NOT EXISTS id uuid DEFAULT gen_random_uuid();
ALTER TABLE wv_agent_tool_calls ADD COLUMN IF NOT EXISTS app_id character varying(128) DEFAULT 'core'::character varying;
ALTER TABLE wv_agent_tool_calls ADD COLUMN IF NOT EXISTS agent_run_id uuid;
ALTER TABLE wv_agent_tool_calls ADD COLUMN IF NOT EXISTS chat_id uuid;
ALTER TABLE wv_agent_tool_calls ADD COLUMN IF NOT EXISTS message_id uuid;
ALTER TABLE wv_agent_tool_calls ADD COLUMN IF NOT EXISTS tool_call_id character varying(60);
ALTER TABLE wv_agent_tool_calls ADD COLUMN IF NOT EXISTS tool_name character varying(128);
ALTER TABLE wv_agent_tool_calls ADD COLUMN IF NOT EXISTS scope character varying(16);
ALTER TABLE wv_agent_tool_calls ADD COLUMN IF NOT EXISTS args jsonb;
ALTER TABLE wv_agent_tool_calls ADD COLUMN IF NOT EXISTS result jsonb;
ALTER TABLE wv_agent_tool_calls ADD COLUMN IF NOT EXISTS status character varying(20);
ALTER TABLE wv_agent_tool_calls ADD COLUMN IF NOT EXISTS error_message text;
ALTER TABLE wv_agent_tool_calls ADD COLUMN IF NOT EXISTS approval_request_id uuid;
ALTER TABLE wv_agent_tool_calls ADD COLUMN IF NOT EXISTS user_name character varying(128);
ALTER TABLE wv_agent_tool_calls ADD COLUMN IF NOT EXISTS started_at timestamp with time zone;
ALTER TABLE wv_agent_tool_calls ADD COLUMN IF NOT EXISTS completed_at timestamp with time zone;
ALTER TABLE wv_agent_tool_calls ADD COLUMN IF NOT EXISTS duration_ms integer;
ALTER TABLE wv_agent_tool_calls ADD COLUMN IF NOT EXISTS created_at timestamp with time zone DEFAULT now();
DO $$
DECLARE col text;
BEGIN
  FOREACH col IN ARRAY ARRAY['id', 'app_id', 'agent_run_id', 'chat_id', 'tool_call_id', 'tool_name', 'status', 'user_name', 'started_at', 'completed_at', 'duration_ms', 'created_at'] LOOP
    IF NOT EXISTS (SELECT 1 FROM wv_agent_tool_calls WHERE to_jsonb(wv_agent_tool_calls.*)->>col IS NULL) THEN
      EXECUTE format('ALTER TABLE wv_agent_tool_calls ALTER COLUMN %I SET NOT NULL', col);
    END IF;
  END LOOP;
END $$;

CREATE TABLE IF NOT EXISTS wv_ai_invocations (
  invocation_id uuid NOT NULL,
  user_name character varying(128),
  session_id character varying(128),
  track_id character varying(128),
  api_name character varying(256),
  model_id character varying(128) NOT NULL,
  mode character varying(16) NOT NULL,
  params jsonb,
  response_text text,
  response_meta jsonb,
  request_tokens integer,
  response_tokens integer,
  elapsed_ms integer,
  error text,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  chat_id uuid,
  message_id uuid,
  source text NOT NULL,
  provider text NOT NULL,
  finish_reason text,
  tool_names text[],
  cache_read_tokens integer,
  cache_write_tokens integer,
  reasoning_tokens integer,
  provider_request_id text,
  agent_id character varying(64),
  domain_id uuid,
  step_index smallint DEFAULT 0 NOT NULL,
  first_token_ms integer,
  cost_usd numeric(10,6),
  cancelled boolean DEFAULT false NOT NULL,
  system_prompt_hash character(16),
  agent_run_id uuid,
  app_id character varying(128) DEFAULT 'core'::character varying NOT NULL
);
ALTER TABLE wv_ai_invocations ADD COLUMN IF NOT EXISTS invocation_id uuid;
ALTER TABLE wv_ai_invocations ADD COLUMN IF NOT EXISTS user_name character varying(128);
ALTER TABLE wv_ai_invocations ADD COLUMN IF NOT EXISTS session_id character varying(128);
ALTER TABLE wv_ai_invocations ADD COLUMN IF NOT EXISTS track_id character varying(128);
ALTER TABLE wv_ai_invocations ADD COLUMN IF NOT EXISTS api_name character varying(256);
ALTER TABLE wv_ai_invocations ADD COLUMN IF NOT EXISTS model_id character varying(128);
ALTER TABLE wv_ai_invocations ADD COLUMN IF NOT EXISTS mode character varying(16);
ALTER TABLE wv_ai_invocations ADD COLUMN IF NOT EXISTS params jsonb;
ALTER TABLE wv_ai_invocations ADD COLUMN IF NOT EXISTS response_text text;
ALTER TABLE wv_ai_invocations ADD COLUMN IF NOT EXISTS response_meta jsonb;
ALTER TABLE wv_ai_invocations ADD COLUMN IF NOT EXISTS request_tokens integer;
ALTER TABLE wv_ai_invocations ADD COLUMN IF NOT EXISTS response_tokens integer;
ALTER TABLE wv_ai_invocations ADD COLUMN IF NOT EXISTS elapsed_ms integer;
ALTER TABLE wv_ai_invocations ADD COLUMN IF NOT EXISTS error text;
ALTER TABLE wv_ai_invocations ADD COLUMN IF NOT EXISTS created_at timestamp with time zone DEFAULT now();
ALTER TABLE wv_ai_invocations ADD COLUMN IF NOT EXISTS chat_id uuid;
ALTER TABLE wv_ai_invocations ADD COLUMN IF NOT EXISTS message_id uuid;
ALTER TABLE wv_ai_invocations ADD COLUMN IF NOT EXISTS source text;
ALTER TABLE wv_ai_invocations ADD COLUMN IF NOT EXISTS provider text;
ALTER TABLE wv_ai_invocations ADD COLUMN IF NOT EXISTS finish_reason text;
ALTER TABLE wv_ai_invocations ADD COLUMN IF NOT EXISTS tool_names text[];
ALTER TABLE wv_ai_invocations ADD COLUMN IF NOT EXISTS cache_read_tokens integer;
ALTER TABLE wv_ai_invocations ADD COLUMN IF NOT EXISTS cache_write_tokens integer;
ALTER TABLE wv_ai_invocations ADD COLUMN IF NOT EXISTS reasoning_tokens integer;
ALTER TABLE wv_ai_invocations ADD COLUMN IF NOT EXISTS provider_request_id text;
ALTER TABLE wv_ai_invocations ADD COLUMN IF NOT EXISTS agent_id character varying(64);
ALTER TABLE wv_ai_invocations ADD COLUMN IF NOT EXISTS domain_id uuid;
ALTER TABLE wv_ai_invocations ADD COLUMN IF NOT EXISTS step_index smallint DEFAULT 0;
ALTER TABLE wv_ai_invocations ADD COLUMN IF NOT EXISTS first_token_ms integer;
ALTER TABLE wv_ai_invocations ADD COLUMN IF NOT EXISTS cost_usd numeric(10,6);
ALTER TABLE wv_ai_invocations ADD COLUMN IF NOT EXISTS cancelled boolean DEFAULT false;
ALTER TABLE wv_ai_invocations ADD COLUMN IF NOT EXISTS system_prompt_hash character(16);
ALTER TABLE wv_ai_invocations ADD COLUMN IF NOT EXISTS agent_run_id uuid;
ALTER TABLE wv_ai_invocations ADD COLUMN IF NOT EXISTS app_id character varying(128) DEFAULT 'core'::character varying;
DO $$
DECLARE col text;
BEGIN
  FOREACH col IN ARRAY ARRAY['invocation_id', 'model_id', 'mode', 'created_at', 'source', 'provider', 'step_index', 'cancelled', 'app_id'] LOOP
    IF NOT EXISTS (SELECT 1 FROM wv_ai_invocations WHERE to_jsonb(wv_ai_invocations.*)->>col IS NULL) THEN
      EXECUTE format('ALTER TABLE wv_ai_invocations ALTER COLUMN %I SET NOT NULL', col);
    END IF;
  END LOOP;
END $$;

-- Indexes
CREATE INDEX IF NOT EXISTS wv_agent_tool_calls_app_idx ON wv_agent_tool_calls USING btree (app_id, created_at);
CREATE INDEX IF NOT EXISTS wv_agent_tool_calls_chat_idx ON wv_agent_tool_calls USING btree (chat_id, created_at);
CREATE INDEX IF NOT EXISTS wv_agent_tool_calls_run_idx ON wv_agent_tool_calls USING btree (agent_run_id, created_at);
CREATE INDEX IF NOT EXISTS wv_agent_tool_calls_tool_idx ON wv_agent_tool_calls USING btree (tool_name, created_at);
CREATE INDEX IF NOT EXISTS wv_ai_invocations_agent_idx ON wv_ai_invocations USING btree (agent_id, created_at DESC) WHERE (agent_id IS NOT NULL);
CREATE INDEX IF NOT EXISTS wv_ai_invocations_agent_run_idx ON wv_ai_invocations USING btree (agent_run_id, created_at);
CREATE INDEX IF NOT EXISTS wv_ai_invocations_app_id_idx ON wv_ai_invocations USING btree (app_id, created_at);
CREATE INDEX IF NOT EXISTS wv_ai_invocations_chat_idx ON wv_ai_invocations USING btree (chat_id, created_at DESC);
CREATE INDEX IF NOT EXISTS wv_ai_invocations_chat_message_idx ON wv_ai_invocations USING btree (chat_id, message_id, step_index);
CREATE INDEX IF NOT EXISTS wv_ai_invocations_created_idx ON wv_ai_invocations USING btree (created_at);
CREATE INDEX IF NOT EXISTS wv_ai_invocations_domain_idx ON wv_ai_invocations USING btree (domain_id, created_at DESC) WHERE (domain_id IS NOT NULL);
CREATE INDEX IF NOT EXISTS wv_ai_invocations_finish_reason_idx ON wv_ai_invocations USING btree (finish_reason, created_at DESC) WHERE (finish_reason IS NOT NULL);
CREATE INDEX IF NOT EXISTS wv_ai_invocations_message_idx ON wv_ai_invocations USING btree (message_id) WHERE (message_id IS NOT NULL);
CREATE INDEX IF NOT EXISTS wv_ai_invocations_model_idx ON wv_ai_invocations USING btree (model_id, created_at DESC);
CREATE INDEX IF NOT EXISTS wv_ai_invocations_provider_idx ON wv_ai_invocations USING btree (provider, created_at DESC);
CREATE INDEX IF NOT EXISTS wv_ai_invocations_source_idx ON wv_ai_invocations USING btree (source, created_at DESC);
CREATE INDEX IF NOT EXISTS wv_ai_invocations_tool_names_idx ON wv_ai_invocations USING gin (tool_names);
CREATE INDEX IF NOT EXISTS wv_ai_invocations_user_idx ON wv_ai_invocations USING btree (user_name, created_at DESC);

-- Constraints (Postgres has no ADD CONSTRAINT IF NOT EXISTS)
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='wv_agent_tool_calls_pkey' AND conrelid='wv_agent_tool_calls'::regclass) THEN
    ALTER TABLE wv_agent_tool_calls ADD CONSTRAINT wv_agent_tool_calls_pkey PRIMARY KEY (id);
  END IF;
END $$;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='wv_ai_invocations_pkey' AND conrelid='wv_ai_invocations'::regclass) THEN
    ALTER TABLE wv_ai_invocations ADD CONSTRAINT wv_ai_invocations_pkey PRIMARY KEY (invocation_id);
  END IF;
END $$;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='wv_agent_tool_calls_chat_tool_unique' AND conrelid='wv_agent_tool_calls'::regclass) THEN
    ALTER TABLE wv_agent_tool_calls ADD CONSTRAINT wv_agent_tool_calls_chat_tool_unique UNIQUE (chat_id, tool_call_id);
  END IF;
END $$;

-- ---------------------------------------------------------------------------
-- Append-only enforcement (carried over verbatim from 20260515_audit_immutability.sql,
-- which was already idempotent: CREATE OR REPLACE + DROP TRIGGER IF EXISTS).
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION wayvo_block_audit_mutation()
RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  RAISE EXCEPTION 'Table % is append-only (audit table). Operation % is blocked.',
    TG_TABLE_NAME, TG_OP
    USING ERRCODE = '42501'; -- insufficient_privilege
END;
$$;

-- Idempotent install: drop-then-create so re-running the migration against
-- a partially-applied environment doesn't fail on duplicate-trigger.
DROP TRIGGER IF EXISTS wv_ai_invocations_immutable ON wv_ai_invocations;
CREATE TRIGGER wv_ai_invocations_immutable
  BEFORE UPDATE OR DELETE ON wv_ai_invocations
  FOR EACH ROW EXECUTE FUNCTION wayvo_block_audit_mutation();

DROP TRIGGER IF EXISTS wv_agent_tool_calls_immutable ON wv_agent_tool_calls;
CREATE TRIGGER wv_agent_tool_calls_immutable
  BEFORE UPDATE OR DELETE ON wv_agent_tool_calls
  FOR EACH ROW EXECUTE FUNCTION wayvo_block_audit_mutation();

-- ---------------------------------------------------------------------------
-- Platform chat columns lifted out of the Command Center migration (see header).
-- ---------------------------------------------------------------------------
ALTER TABLE wv_chat ADD COLUMN IF NOT EXISTS domain_id uuid;
CREATE INDEX IF NOT EXISTS wv_chat_domain_idx ON wv_chat(domain_id);

-- Free-text correction captured alongside a thumbs-down vote.
ALTER TABLE wv_chat_vote ADD COLUMN IF NOT EXISTS feedback_text text;
