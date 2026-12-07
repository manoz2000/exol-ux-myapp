-- Migration: 20261101_server_nodes.sql

-- One row per server process in every mode, for the Health page. Separate from wv_scheduler_nodes,
-- where a row is proof that a scheduler identity is alive (`reapStaleSchedules`): a web pod must not
-- keep a dead identity's schedules.
CREATE TABLE IF NOT EXISTS wv_server_nodes (
  app_id          VARCHAR(128) NOT NULL,
  node_id         VARCHAR(128) NOT NULL,
  pid             INTEGER      NOT NULL,
  scheduler_id    VARCHAR(128) NOT NULL,
  modes           VARCHAR(32)  NOT NULL,
  app_version     VARCHAR(128),
  core_version    VARCHAR(64),
  node_version    VARCHAR(32),
  started_at      TIMESTAMPTZ  NOT NULL,
  last_seen_at    TIMESTAMPTZ  NOT NULL,
  cpu_cores       REAL,
  memory_mb       INTEGER,
  heap_used_mb    INTEGER,
  pool_total      INTEGER,
  pool_idle       INTEGER,
  pool_waiting    INTEGER,
  ro_pool_total   INTEGER,
  ro_pool_idle    INTEGER,
  ro_pool_waiting INTEGER,
  sse_clients     INTEGER,
  PRIMARY KEY (app_id, node_id, pid)
);

-- The Health page's due workflows, the same rows `retryWorkflowExecutions` claims.
CREATE INDEX IF NOT EXISTS wv_workflow_executions_due
  ON wv_workflow_executions (app_id, scheduler_id, next_retry_at)
  WHERE status = 'paused' AND next_retry_at IS NOT NULL;
