-- Migration: 20261018_cc_evals.sql
-- requires-feature: commandCenter
--
-- Command Center model evals: run a set of questions (cases) through the Command Center agent with
-- several candidate models, grade each answer by executing the model's SQL next to a golden SQL and
-- comparing result sets, and keep every attempt so runs can be compared case by case later (a new
-- model version, a prompt or rule change). Suites and cases are owned by the consuming app (seeded
-- from code like the domain itself, or promoted from real chats later); candidates are admin data.
--
-- Scoping: every table carries `app_id`; a default of 'core' is a convenience for single-app
-- databases, not isolation — actions, DataSources and the runner all filter by the current app.
--
-- Ids are UUIDv7 supplied by the application (`generateUUID()`), never a database default (see
-- `src/lib/core/common/__tests__/uuid-v7-coverage.test.ts`). The three seeded candidates below use
-- fixed ids so apps and tests can refer to them.

-- ── Suites ──────────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS cc_eval_suites (
  suite_id      uuid PRIMARY KEY,
  app_id        varchar(128) NOT NULL DEFAULT 'core',
  domain_id     uuid NOT NULL REFERENCES cc_domains(domain_id) ON DELETE CASCADE,
  slug          varchar(64) NOT NULL,
  name          text NOT NULL,
  description   text,
  -- regression: cases derived from the domain's own examples and rules (what the prompt already shows)
  -- heldout:    authored cases the prompt has never seen — the leaderboard
  -- adhoc:      cases added from the UI or promoted from chats
  kind          varchar(16) NOT NULL CHECK (kind IN ('regression', 'heldout', 'adhoc')),
  is_active     boolean NOT NULL DEFAULT true,
  created_at    timestamptz NOT NULL DEFAULT now(),
  created_by    varchar(128) NOT NULL DEFAULT 'system',
  updated_at    timestamptz NOT NULL DEFAULT now(),
  updated_by    varchar(128) NOT NULL DEFAULT 'system',
  CONSTRAINT cc_eval_suites_app_slug_key UNIQUE (app_id, slug)
);

-- ── Cases ───────────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS cc_eval_cases (
  case_id           uuid PRIMARY KEY,
  app_id            varchar(128) NOT NULL DEFAULT 'core',
  suite_id          uuid NOT NULL REFERENCES cc_eval_suites(suite_id) ON DELETE CASCADE,
  domain_id         uuid NOT NULL REFERENCES cc_domains(domain_id) ON DELETE CASCADE,
  -- NULL only for the reference kinds, whose question lives on the example / rule row.
  question          text,
  -- `PageContext` (path, title, summary, facts, snapshot) or NULL for a cold question.
  page_context      jsonb,
  expected_kind     varchar(16) NOT NULL
                    CHECK (expected_kind IN ('sql', 'tool', 'metric', 'none', 'example_ref', 'rule_ref')),
  -- sql: {sql, minGoldenRows?, answer?: 'final'|'any', ordered?}  tool: {toolName, argsMatch?}
  -- metric: {metricId, argsMatch?}  none: {textMatch, expectClarification?}
  -- example_ref: {exampleId}  rule_ref: {ruleId}
  expected          jsonb NOT NULL,
  expected_tools    text[] NOT NULL DEFAULT '{}'::text[],
  forbidden_tools   text[] NOT NULL DEFAULT '{}'::text[],
  difficulty        varchar(8) NOT NULL CHECK (difficulty IN ('easy', 'medium', 'hard')),
  area              varchar(32),
  -- seed: emitted by the app's seed migration · authored: written in the UI · promoted: from a chat
  source            varchar(16) NOT NULL CHECK (source IN ('authored', 'seed', 'promoted')),
  origin_chat_id    uuid,
  origin_message_id uuid,
  is_active         boolean NOT NULL DEFAULT true,
  version           integer NOT NULL DEFAULT 1,
  created_at        timestamptz NOT NULL DEFAULT now(),
  created_by        varchar(128) NOT NULL DEFAULT 'system',
  updated_at        timestamptz NOT NULL DEFAULT now(),
  updated_by        varchar(128) NOT NULL DEFAULT 'system',
  CONSTRAINT cc_eval_cases_ref_has_no_question
    CHECK ((expected_kind IN ('example_ref', 'rule_ref')) = (question IS NULL))
);

CREATE INDEX IF NOT EXISTS cc_eval_cases_suite_active_idx ON cc_eval_cases (suite_id, is_active);
CREATE INDEX IF NOT EXISTS cc_eval_cases_domain_idx ON cc_eval_cases (domain_id);

-- ── Candidates ──────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS cc_eval_candidates (
  candidate_id      uuid PRIMARY KEY,
  app_id            varchar(128) NOT NULL DEFAULT 'core',
  provider          varchar(32) NOT NULL,
  provider_model_id varchar(128) NOT NULL,
  display_name      varchar(128) NOT NULL,
  -- `ModelEconomics`: prices per 1M tokens and context limits. Snapshotted onto each run.
  economics         jsonb NOT NULL,
  -- NULL = the provider's default effort.
  effort            varchar(8) CHECK (effort IS NULL OR effort IN ('low', 'medium', 'high', 'xhigh', 'max')),
  -- OpenRouter routing pin: {order?: string[], allowFallbacks?: boolean}
  openrouter        jsonb,
  enabled           boolean NOT NULL DEFAULT true,
  -- Seeded by core; the UI shows them read-only.
  is_reference      boolean NOT NULL DEFAULT false,
  sort_order        integer NOT NULL DEFAULT 100,
  created_at        timestamptz NOT NULL DEFAULT now(),
  created_by        varchar(128) NOT NULL DEFAULT 'system',
  updated_at        timestamptz NOT NULL DEFAULT now(),
  updated_by        varchar(128) NOT NULL DEFAULT 'system'
);

CREATE UNIQUE INDEX IF NOT EXISTS cc_eval_candidates_model_effort_key
  ON cc_eval_candidates (app_id, provider, provider_model_id, COALESCE(effort, ''));

-- ── Runs ────────────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS cc_eval_runs (
  run_id               uuid PRIMARY KEY,
  app_id               varchar(128) NOT NULL DEFAULT 'core',
  suite_id             uuid NOT NULL REFERENCES cc_eval_suites(suite_id) ON DELETE CASCADE,
  candidate_ids        uuid[] NOT NULL,
  repeats              smallint NOT NULL CHECK (repeats BETWEEN 1 AND 10),
  concurrency          smallint NOT NULL DEFAULT 3 CHECK (concurrency BETWEEN 1 AND 8),
  attempt_timeout_ms   integer NOT NULL DEFAULT 180000 CHECK (attempt_timeout_ms BETWEEN 30000 AND 600000),
  judge_enabled        boolean NOT NULL DEFAULT false,
  -- The judge model, as a candidate spec; must not be one of the candidates.
  judge_candidate_spec jsonb,
  status               varchar(16) NOT NULL DEFAULT 'queued'
                       CHECK (status IN ('queued', 'running', 'done', 'failed', 'cancelled')),
  total_count          integer NOT NULL DEFAULT 0,
  done_count           integer NOT NULL DEFAULT 0,
  pass_count           integer NOT NULL DEFAULT 0,
  error_count          integer NOT NULL DEFAULT 0,
  is_baseline          boolean NOT NULL DEFAULT false,
  notes                text,
  -- {candidates: [EvalCandidateSpec], judgeCandidateSpec, excludedTools, domainFingerprint, runnerVersion}
  config_snapshot      jsonb NOT NULL,
  -- The user the runner impersonates: domain audience and permissions are theirs.
  started_by           varchar(128) NOT NULL,
  started_at           timestamptz,
  finished_at          timestamptz,
  cancel_requested_at  timestamptz,
  error                text,
  created_at           timestamptz NOT NULL DEFAULT now(),
  created_by           varchar(128) NOT NULL DEFAULT 'system',
  updated_at           timestamptz NOT NULL DEFAULT now(),
  updated_by           varchar(128) NOT NULL DEFAULT 'system'
);

CREATE INDEX IF NOT EXISTS cc_eval_runs_suite_created_idx ON cc_eval_runs (suite_id, created_at DESC);
CREATE INDEX IF NOT EXISTS cc_eval_runs_active_idx ON cc_eval_runs (app_id, status)
  WHERE status IN ('queued', 'running');
-- One baseline per suite.
CREATE UNIQUE INDEX IF NOT EXISTS cc_eval_runs_one_baseline_per_suite ON cc_eval_runs (app_id, suite_id)
  WHERE is_baseline;

-- ── Attempts ────────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS cc_eval_attempts (
  attempt_id          uuid PRIMARY KEY,
  app_id              varchar(128) NOT NULL DEFAULT 'core',
  run_id              uuid NOT NULL REFERENCES cc_eval_runs(run_id) ON DELETE CASCADE,
  case_id             uuid NOT NULL REFERENCES cc_eval_cases(case_id) ON DELETE CASCADE,
  candidate_id        uuid NOT NULL REFERENCES cc_eval_candidates(candidate_id) ON DELETE CASCADE,
  repeat_idx          smallint NOT NULL,
  status              varchar(16) NOT NULL DEFAULT 'queued'
                      CHECK (status IN ('queued', 'running', 'done', 'skipped')),
  -- Fencing: the worker that claimed the attempt; a completion from an older claim is discarded.
  claim_token         uuid,
  claim_generation    smallint NOT NULL DEFAULT 0,
  deadline_at         timestamptz,
  verdict             varchar(16) CHECK (verdict IS NULL OR verdict IN ('pass', 'fail', 'inconclusive', 'error')),
  fail_reason         varchar(24),
  flags               text[] NOT NULL DEFAULT '{}'::text[],
  -- Every grading input, frozen at materialization (`EvalCaseSnapshot`).
  case_snapshot       jsonb NOT NULL,
  agent_run_id        uuid,
  response_text       text,
  final_answer        jsonb,
  sql_emitted         text,
  tool_names          text[] NOT NULL DEFAULT '{}'::text[],
  tool_calls          jsonb,
  result_candidate    jsonb,
  result_golden       jsonb,
  grade_detail        text,
  steps               smallint,
  request_tokens      integer,
  response_tokens     integer,
  cache_read_tokens   integer,
  reasoning_tokens    integer,
  cost_usd            numeric(12, 6),
  provider_cost_usd   numeric(12, 6),
  elapsed_ms          integer,
  requested_model     varchar(160),
  served_model        varchar(160),
  upstream_provider   varchar(64),
  system_prompt_hash  varchar(64),
  judge               jsonb,
  error               text,
  retry_count         smallint NOT NULL DEFAULT 0,
  started_at          timestamptz,
  finished_at         timestamptz,
  created_at          timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT cc_eval_attempts_unique_cell UNIQUE (run_id, case_id, candidate_id, repeat_idx)
);

CREATE INDEX IF NOT EXISTS cc_eval_attempts_run_status_idx ON cc_eval_attempts (run_id, status);
CREATE INDEX IF NOT EXISTS cc_eval_attempts_case_candidate_idx ON cc_eval_attempts (case_id, candidate_id);
CREATE INDEX IF NOT EXISTS cc_eval_attempts_running_deadline_idx ON cc_eval_attempts (deadline_at)
  WHERE status = 'running';

-- ── Reference candidates ────────────────────────────────────
--
-- Claude Haiku 5.5 at medium effort (the chat's default), Haiku 5.5 at low effort, and Claude
-- Sonnet 5.5 at the provider's default effort — all through OpenRouter, which is how core's
-- `configureOpenRouterModels` wires them. Economics mirror `ANTHROPIC_*_ECONOMICS` in
-- `src/lib/chat/ai/model-economics.ts`. Guarded so an admin's edit is never overwritten.

INSERT INTO cc_eval_candidates
  (candidate_id, app_id, provider, provider_model_id, display_name, economics, effort, enabled, is_reference, sort_order,
   created_by, updated_by)
VALUES
  ('019a1e00-0000-7000-8000-0000000c0001', 'core', 'openrouter', 'anthropic/claude-haiku-5.5',
   'Claude Haiku 5.5 (medium effort)',
   '{"inputPer1M": 0.1, "outputPer1M": 0.5, "contextTotalMax": 1000000, "contextOutputMax": 128000, "longContext": {"aboveInputTokens": 100000, "inputPer1M": 0.5, "outputPer1M": 2.5}}'::jsonb,
   'medium', true, true, 10, 'system', 'system'),
  ('019a1e00-0000-7000-8000-0000000c0002', 'core', 'openrouter', 'anthropic/claude-haiku-5.5',
   'Claude Haiku 5.5 (low effort)',
   '{"inputPer1M": 0.1, "outputPer1M": 0.5, "contextTotalMax": 1000000, "contextOutputMax": 128000, "longContext": {"aboveInputTokens": 100000, "inputPer1M": 0.5, "outputPer1M": 2.5}}'::jsonb,
   'low', true, false, 20, 'system', 'system'),
  ('019a1e00-0000-7000-8000-0000000c0003', 'core', 'openrouter', 'anthropic/claude-sonnet-5.5',
   'Claude Sonnet 5.5',
   '{"inputPer1M": 2, "outputPer1M": 10, "contextTotalMax": 1000000, "contextOutputMax": 128000}'::jsonb,
   NULL, true, true, 30, 'system', 'system')
ON CONFLICT (candidate_id) DO UPDATE SET
  display_name = EXCLUDED.display_name,
  economics    = EXCLUDED.economics,
  effort       = EXCLUDED.effort,
  is_reference = EXCLUDED.is_reference,
  sort_order   = EXCLUDED.sort_order,
  updated_at   = now()
WHERE cc_eval_candidates.updated_by = 'system'
  AND (cc_eval_candidates.display_name, cc_eval_candidates.economics, cc_eval_candidates.effort,
       cc_eval_candidates.is_reference, cc_eval_candidates.sort_order)
      IS DISTINCT FROM
      (EXCLUDED.display_name, EXCLUDED.economics, EXCLUDED.effort, EXCLUDED.is_reference, EXCLUDED.sort_order);
