-- Migration: 20261029_durable_functions.sql
-- requires-feature: durable
--
-- Durable functions: a process written as one async function, whose operations are journaled here so
-- that a re-run after a crash, deploy, retry or wait returns the saved outcomes and continues at the
-- first unfinished operation. Invariants (lock order, the fence, scheduler scope):
-- .claude/rules/durable-functions.md.
--
-- Additive, new tables only. `scheduler_id` is OWNERSHIP, not routing: a run, wait or event belongs
-- to the scheduler that stamped it, and every query filters on it along with `app_id`.

CREATE TABLE IF NOT EXISTS wv_durable_run (
    id                uuid         PRIMARY KEY,
    app_id            varchar(40)  NOT NULL,
    scheduler_id      varchar(255) NOT NULL,
    function_name     varchar(100) NOT NULL,
    function_version  integer      NOT NULL,
    -- NULL once pruned: `input_hash` alone is kept, for the idempotency comparison.
    input             jsonb,
    input_hash        char(64)     NOT NULL,
    status            varchar(16)  NOT NULL,
    output            jsonb,
    error             jsonb,
    started_by        varchar(128) NOT NULL,
    parent_run_id     uuid,
    parent_seq        integer,
    idempotency_key   varchar(255),
    -- The fencing generation: bumped by every claim, cancel and retry.
    attempt           integer      NOT NULL DEFAULT 0,
    due_at            timestamptz,
    lease_owner       varchar(255),
    lease_expires_at  timestamptz,
    recoveries        integer      NOT NULL DEFAULT 0,
    revision          integer      NOT NULL DEFAULT 0,
    created_at        timestamptz  NOT NULL DEFAULT now(),
    updated_at        timestamptz  NOT NULL DEFAULT now(),
    finished_at       timestamptz,
    pruned_at         timestamptz,
    CONSTRAINT wv_durable_run_status_check CHECK (
      status IN ('queued', 'running', 'sleeping', 'waiting', 'completed', 'failed', 'cancelled')
    )
);

CREATE UNIQUE INDEX IF NOT EXISTS wv_durable_run_idempotency_idx
    ON wv_durable_run (app_id, scheduler_id, function_name, idempotency_key)
    WHERE idempotency_key IS NOT NULL;
CREATE INDEX IF NOT EXISTS wv_durable_run_claim_idx
    ON wv_durable_run (app_id, scheduler_id, status, due_at)
    WHERE status IN ('queued', 'running', 'sleeping', 'waiting');
CREATE INDEX IF NOT EXISTS wv_durable_run_parent_idx
    ON wv_durable_run (parent_run_id) WHERE parent_run_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS wv_durable_run_list_idx ON wv_durable_run (app_id, created_at DESC);
CREATE INDEX IF NOT EXISTS wv_durable_run_finished_idx
    ON wv_durable_run (finished_at) WHERE finished_at IS NOT NULL;

CREATE TABLE IF NOT EXISTS wv_durable_step (
    run_id           uuid         NOT NULL REFERENCES wv_durable_run(id) ON DELETE CASCADE,
    seq              integer      NOT NULL,
    step_key         varchar(140) NOT NULL,
    kind             varchar(8)   NOT NULL,
    descriptor_hash  char(64)     NOT NULL,
    status           varchar(10)  NOT NULL,
    -- Incremented BEFORE an external execution, so a crash uses up the retry budget.
    attempts         integer      NOT NULL DEFAULT 0,
    next_attempt_at  timestamptz,
    wake_at          timestamptz,
    result           jsonb,
    error            jsonb,
    created_at       timestamptz  NOT NULL DEFAULT now(),
    updated_at       timestamptz  NOT NULL DEFAULT now(),
    PRIMARY KEY (run_id, seq),
    CONSTRAINT wv_durable_step_kind_check CHECK (kind IN ('step', 'sleep', 'wait', 'invoke')),
    CONSTRAINT wv_durable_step_status_check CHECK (status IN ('pending', 'running', 'succeeded', 'failed'))
);

-- What a parked run is waiting for.
CREATE TABLE IF NOT EXISTS wv_durable_wait (
    run_id        uuid         NOT NULL REFERENCES wv_durable_run(id) ON DELETE CASCADE,
    seq           integer      NOT NULL,
    app_id        varchar(40)  NOT NULL,
    scheduler_id  varchar(255) NOT NULL,
    kind          varchar(8)   NOT NULL,
    event_name    varchar(200),
    event_key     varchar(255),
    child_run_id  uuid,
    expires_at    timestamptz,
    status        varchar(10)  NOT NULL,
    created_at    timestamptz  NOT NULL DEFAULT now(),
    PRIMARY KEY (run_id, seq),
    CONSTRAINT wv_durable_wait_kind_check CHECK (kind IN ('event', 'child')),
    CONSTRAINT wv_durable_wait_status_check CHECK (status IN ('pending', 'resolved', 'timed_out', 'cancelled'))
);

CREATE INDEX IF NOT EXISTS wv_durable_wait_event_idx
    ON wv_durable_wait (app_id, scheduler_id, event_name, event_key) WHERE status = 'pending';
CREATE INDEX IF NOT EXISTS wv_durable_wait_child_idx
    ON wv_durable_wait (child_run_id) WHERE status = 'pending' AND child_run_id IS NOT NULL;

-- The inbox: an event waits here until exactly one wait consumes it.
CREATE TABLE IF NOT EXISTS wv_durable_event (
    id               uuid         PRIMARY KEY,
    app_id           varchar(40)  NOT NULL,
    scheduler_id     varchar(255) NOT NULL,
    name             varchar(200) NOT NULL,
    key              varchar(255) NOT NULL,
    event_id         varchar(255) NOT NULL,
    payload          jsonb        NOT NULL,
    received_at      timestamptz  NOT NULL DEFAULT now(),
    expires_at       timestamptz  NOT NULL,
    consumed_by_run  uuid,
    consumed_by_seq  integer,
    CONSTRAINT wv_durable_event_dedup UNIQUE (app_id, scheduler_id, name, event_id)
);

CREATE INDEX IF NOT EXISTS wv_durable_event_match_idx
    ON wv_durable_event (app_id, scheduler_id, name, key, received_at) WHERE consumed_by_run IS NULL;
CREATE INDEX IF NOT EXISTS wv_durable_event_consumed_idx
    ON wv_durable_event (consumed_by_run) WHERE consumed_by_run IS NOT NULL;
CREATE INDEX IF NOT EXISTS wv_durable_event_expiry_idx
    ON wv_durable_event (expires_at) WHERE consumed_by_run IS NULL;
