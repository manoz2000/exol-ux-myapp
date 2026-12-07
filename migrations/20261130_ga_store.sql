-- Migration: 20261130_ga_store.sql
-- requires-feature: governedAnalytics
--
-- Governed analytics, the store (src/lib/analytics/db/tables.ts): the engine's app state. Every row carries the app
-- (`app_id`, core's appId config) and the analytics world (`world_id`, `defineAnalyticsWorld({ id })`) it belongs to,
-- and every key, foreign key and index leads with them, so two apps sharing a database, or two worlds in one app, never
-- read or collide with each other's definitions, pins, sessions or jobs, even where their ids overlap (seeded
-- definition ids are words, not UUIDs).
--
-- Dashboards belong to an app, not a world: a dashboard may hold tiles from several worlds, and each tile names the
-- world of its pin (`wv_ga_dashboard_tiles.world_id`). Owner, user and persona columns hold core's
-- session.user.userName.
--
-- Gated: an app that never switches governed analytics on gets none of these tables. Creates only its own objects,
-- and every statement is safe to run again over itself.

CREATE TABLE IF NOT EXISTS wv_ga_definitions (
  app_id        TEXT NOT NULL,
  world_id      TEXT NOT NULL,
  definition_id TEXT NOT NULL,
  owner         TEXT NOT NULL,
  name          TEXT NOT NULL,
  visibility    TEXT NOT NULL,
  definition    JSONB NOT NULL,
  audit         JSONB,
  confirmations JSONB NOT NULL DEFAULT '[]',
  promoted_to   TEXT,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (app_id, world_id, definition_id)
);

CREATE TABLE IF NOT EXISTS wv_ga_pins (
  app_id           TEXT NOT NULL,
  world_id         TEXT NOT NULL,
  pin_id           TEXT NOT NULL,
  owner            TEXT NOT NULL,
  definition_id    TEXT NOT NULL,
  parameter_values JSONB NOT NULL DEFAULT '{}',
  viz_override     JSONB,
  version_policy   JSONB NOT NULL DEFAULT '"current"',
  created_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
  readings         JSONB,
  updated          JSONB,
  scope            JSONB,
  history          JSONB,
  PRIMARY KEY (app_id, world_id, pin_id),
  FOREIGN KEY (app_id, world_id, definition_id) REFERENCES wv_ga_definitions (app_id, world_id, definition_id)
);
CREATE INDEX IF NOT EXISTS wv_ga_pins_definition_idx ON wv_ga_pins (app_id, world_id, definition_id);

CREATE TABLE IF NOT EXISTS wv_ga_dashboards (
  app_id       TEXT NOT NULL,
  dashboard_id TEXT NOT NULL,
  owner        TEXT NOT NULL,
  title        TEXT NOT NULL,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  layout       JSONB NOT NULL DEFAULT '{}',
  PRIMARY KEY (app_id, dashboard_id)
);

CREATE TABLE IF NOT EXISTS wv_ga_dashboard_tiles (
  app_id       TEXT NOT NULL,
  dashboard_id TEXT NOT NULL,
  world_id     TEXT NOT NULL,
  pin_id       TEXT NOT NULL,
  position     INTEGER NOT NULL,
  size         TEXT NOT NULL DEFAULT 'half',
  PRIMARY KEY (app_id, dashboard_id, world_id, pin_id),
  FOREIGN KEY (app_id, dashboard_id) REFERENCES wv_ga_dashboards (app_id, dashboard_id) ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS wv_ga_dashboard_tiles_pin_idx ON wv_ga_dashboard_tiles (app_id, world_id, pin_id);

CREATE TABLE IF NOT EXISTS wv_ga_question_sessions (
  app_id     TEXT NOT NULL,
  world_id   TEXT NOT NULL,
  session_id TEXT NOT NULL,
  persona    TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  turns      JSONB NOT NULL DEFAULT '[]',
  version    INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (app_id, world_id, session_id)
);
CREATE INDEX IF NOT EXISTS wv_ga_question_sessions_persona_idx
  ON wv_ga_question_sessions (app_id, world_id, persona, created_at DESC);

CREATE TABLE IF NOT EXISTS wv_ga_audit (
  audit_id     BIGSERIAL PRIMARY KEY,
  app_id       TEXT NOT NULL,
  world_id     TEXT NOT NULL,
  at           TIMESTAMPTZ NOT NULL DEFAULT now(),
  actor        TEXT NOT NULL,
  action       TEXT NOT NULL,
  subject_id   TEXT NOT NULL,
  subject_name TEXT NOT NULL,
  detail       JSONB NOT NULL DEFAULT '{}'
);
CREATE INDEX IF NOT EXISTS wv_ga_audit_subject_idx ON wv_ga_audit (app_id, world_id, subject_id, audit_id DESC);

CREATE TABLE IF NOT EXISTS wv_ga_metric_runs (
  run_id      BIGSERIAL PRIMARY KEY,
  app_id      TEXT NOT NULL,
  world_id    TEXT NOT NULL,
  metric_id   TEXT NOT NULL,
  user_id     TEXT NOT NULL,
  params      JSONB NOT NULL,
  duration_ms INTEGER NOT NULL,
  truncated   BOOLEAN NOT NULL,
  ran_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  near_misses JSONB NOT NULL DEFAULT '[]',
  jev         JSONB NOT NULL DEFAULT '[]',
  question    TEXT,
  route       JSONB,
  cost        JSONB,
  trust       TEXT,
  assumptions INTEGER
);
CREATE INDEX IF NOT EXISTS wv_ga_metric_runs_metric_idx ON wv_ga_metric_runs (app_id, world_id, metric_id, ran_at DESC);

CREATE TABLE IF NOT EXISTS wv_ga_near_misses (
  near_miss_id  BIGSERIAL PRIMARY KEY,
  app_id        TEXT NOT NULL,
  world_id      TEXT NOT NULL,
  definition_id TEXT NOT NULL,
  kind          TEXT NOT NULL,
  diff          TEXT NOT NULL,
  user_id       TEXT NOT NULL,
  question      TEXT NOT NULL,
  spec          JSONB NOT NULL,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS wv_ga_near_misses_definition_idx
  ON wv_ga_near_misses (app_id, world_id, definition_id, created_at DESC);

CREATE TABLE IF NOT EXISTS wv_ga_suggestions (
  suggestion_id         BIGSERIAL PRIMARY KEY,
  app_id                TEXT NOT NULL,
  world_id              TEXT NOT NULL,
  definition_id         TEXT NOT NULL,
  from_user             TEXT NOT NULL,
  question              TEXT,
  spec                  JSONB NOT NULL,
  diff                  TEXT NOT NULL,
  note                  TEXT,
  status                TEXT NOT NULL DEFAULT 'open',
  created_at            TIMESTAMPTZ NOT NULL DEFAULT now(),
  resolved_by           TEXT,
  resolved_at           TIMESTAMPTZ,
  resolution_note       TEXT,
  adopted_definition_id TEXT,
  hidden_by             JSONB NOT NULL DEFAULT '[]'
);
CREATE INDEX IF NOT EXISTS wv_ga_suggestions_definition_idx
  ON wv_ga_suggestions (app_id, world_id, definition_id, created_at DESC);

CREATE TABLE IF NOT EXISTS wv_ga_notices (
  notice_id     BIGSERIAL PRIMARY KEY,
  app_id        TEXT NOT NULL,
  world_id      TEXT NOT NULL,
  user_id       TEXT NOT NULL,
  text          TEXT NOT NULL,
  definition_id TEXT,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  dismissed_at  TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS wv_ga_notices_user_idx ON wv_ga_notices (app_id, world_id, user_id) WHERE dismissed_at IS NULL;

CREATE TABLE IF NOT EXISTS wv_ga_metric_skips (
  skip_id    BIGSERIAL PRIMARY KEY,
  app_id     TEXT NOT NULL,
  world_id   TEXT NOT NULL,
  question   TEXT NOT NULL,
  reason     TEXT NOT NULL,
  best_score DOUBLE PRECISION,
  best_id    TEXT,
  user_id    TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- One row per model call: the model the provider reported, the tokens split the way they are priced, our price and
-- the provider's own reported cost. Kept apart from wv_ai_invocations for the first release.
CREATE TABLE IF NOT EXISTS wv_ga_model_calls (
  call_id            BIGSERIAL PRIMARY KEY,
  app_id             TEXT NOT NULL,
  world_id           TEXT NOT NULL,
  called_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
  user_id            TEXT NOT NULL,
  source             TEXT NOT NULL,
  model              TEXT NOT NULL,
  provider           TEXT,
  input_tokens       INTEGER NOT NULL DEFAULT 0,
  cache_read_tokens  INTEGER NOT NULL DEFAULT 0,
  cache_write_tokens INTEGER NOT NULL DEFAULT 0,
  output_tokens      INTEGER NOT NULL DEFAULT 0,
  reasoning_tokens   INTEGER NOT NULL DEFAULT 0,
  cost_usd           NUMERIC(12, 6),
  reported_cost_usd  NUMERIC(12, 6),
  duration_ms        INTEGER NOT NULL,
  finish_reason      TEXT,
  error              TEXT
);
CREATE INDEX IF NOT EXISTS wv_ga_model_calls_called_idx ON wv_ga_model_calls (app_id, world_id, called_at DESC);

-- An answer started in the background. One live attempt at a time: a worker publishes only while its attempt is the
-- job's, the job is running and its lease has not run out. `access_scope` is the row-level access the answer ran
-- under; a finished result is served only to a caller under the same access (readAnswerJob).
CREATE TABLE IF NOT EXISTS wv_ga_answer_jobs (
  app_id       TEXT NOT NULL,
  world_id     TEXT NOT NULL,
  job_id       TEXT NOT NULL,
  session_id   TEXT NOT NULL,
  user_id      TEXT NOT NULL,
  attempt_id   TEXT NOT NULL,
  status       TEXT NOT NULL DEFAULT 'running' CHECK (status IN ('running', 'succeeded', 'failed', 'expired')),
  lease_until  TIMESTAMPTZ NOT NULL,
  request      JSONB NOT NULL,
  access_scope JSONB NOT NULL,
  result       JSONB,
  error        JSONB,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  finished_at  TIMESTAMPTZ,
  PRIMARY KEY (app_id, world_id, job_id),
  FOREIGN KEY (app_id, world_id, session_id)
    REFERENCES wv_ga_question_sessions (app_id, world_id, session_id) ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS wv_ga_answer_jobs_session_idx
  ON wv_ga_answer_jobs (app_id, world_id, session_id, created_at DESC);
