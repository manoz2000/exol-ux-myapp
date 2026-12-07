-- Migration: 20260806_flow_framework.sql
-- requires-feature: flow
-- Wayvo Flow (data integration) — the complete schema.
--
-- connection -> stream -> run -> staging, plus mapping/record-audit for registered targets.
--
-- This file is the consolidation of the thirteen migrations Flow's build produced between
-- 2026-08-06 and 2026-08-11. They were collapsed while Flow was still unreleased — never merged
-- to main, never published, applied to no database but a developer's local one — so no deployment
-- ever ran the intermediate steps and none of the ALTERs need to survive as separate history.
-- Each column, index and constraint below therefore appears in its FINAL form, with the reasoning
-- that earned it kept in place. Once this ships, the usual rule resumes: this file is applied, its
-- checksum is recorded, and it is NOT edited. Changes come as new migrations.
--
-- Connector types (postgres | workday | netsuite | rest) live in the code registry
-- (src/lib/flow/registry.ts), never in a table.
-- Credentials live only in wv_flow_connection.config, AES-256-GCM encrypted via
-- encryptConfig(); there is deliberately no plaintext secret column. Operational auth
-- state (auth_status, requires_reauth, authorized_by/at, last_auth_error) is stored in
-- plain columns so the UI never needs a decryption path to show status.
--
-- ---------------------------------------------------------------------------
-- Two schema-wide guarantees, stated once here rather than at each table
-- ---------------------------------------------------------------------------
--
-- ## 1 — CHECK constraints on enumerated columns
--
-- Every status/kind/mode column is a `varchar` holding one of a closed set declared in
-- `src/lib/flow/types.ts`. Nothing would otherwise stop a typo'd value being stored, and a bad
-- `status` is not inert: `claimQueuedRuns` selects on it, `streamHasActiveRun` counts on it, and
-- the retention sweep deletes on it. A run stuck in a status no code recognises is invisible to
-- all three. The rule the application already enforces on every write it makes is worth nothing
-- the moment a write happens some other way — a fix-up by hand, a support script, a future code
-- path that forgets — because the corrupted row is then indistinguishable from a good one until
-- an engine invariant trips over it much later.
--
-- The values are duplicated from `types.ts`, which is a real cost — two places to change when a
-- value is added. That is accepted deliberately: the whole point is a guarantee that holds when
-- the application is not the writer, and a constraint derived from application code at runtime
-- would not be one. This file is the second declaration on purpose. `flow-constraints-live-sql`
-- asserts the two agree, so they cannot drift silently — and it has already earned its keep:
-- adding the `reconcile` step type made that suite fail until the schema agreed.
--
-- ## 2 — every foreign key is TENANT-CONSISTENT, and DEFERRABLE
--
-- Each FK carries `app_id` alongside the id, so a stream in tenant A cannot point at a connection
-- in tenant B. That is not hypothetical: `FlowStreamsDS`'s cross-layer fix 2 exists because
-- exactly this was reachable through the API — a foreign `connectionId` produced a row in the
-- attacker's tenant pointing at the victim's connection, whose credentials the engine would then
-- decrypt and use. The application check stays; this makes the state unrepresentable rather than
-- merely unreachable through one door. Each parent carries a `UNIQUE (id, app_id)` for the
-- composite reference to target; `id` is already the primary key, so the pair is unique by
-- construction and the index buys the reference, not a new guarantee.
--
-- `ON DELETE` is CASCADE on the ownership edges and NO ACTION on the audit-trail edges, whose
-- whole purpose is to refuse a delete that would strand history. `flow-constraints-live-sql`
-- pins every one of them; read it before changing any.
--
-- Deliberately WITHOUT a foreign key: `wv_flow_staging_record.first_seen_run_id` and
-- `last_seen_run_id`. Those are lineage notes about which run last touched a record, and run
-- history is pruned on a retention schedule that staging outlives. A FK there would either block
-- retention or cascade staging away with it; both are worse than a dangling id whose only
-- consumer is a diagnostic.
--
-- DEFERRABLE INITIALLY IMMEDIATE changes nothing for any write the application makes: each
-- statement is still checked as it runs. What it adds is the *option* for one transaction to say
-- `SET CONSTRAINTS ALL DEFERRED` and have the checks happen at COMMIT instead. Several app-scoping
-- suites need that: they prove an SQL predicate (`app_id = $1`) excludes a foreign-tenant row
-- *independently*, and the fixture has to be a foreign-tenant row otherwise identical to ours —
-- same stream, same scope, same code — so that nothing but the predicate can separate them
-- (`flow-error-groups`: "a fixture that minted a fresh stream per app would pass with the
-- predicate removed"). Two other ways of making room for that fixture were tried and are both
-- wrong: dropping the constraint inside the test's own transaction looks sound because Postgres
-- DDL is transactional, but the code under test may itself commit — several helpers in
-- `core/server/db.ts` do — and a committed drop silently strips a production constraint from the
-- developer's database (this happened; `wv_flow_staging_record_fk1` had to be restored by hand).
-- Dropping around the test on the pool is safe against commits, but the live-SQL suites share one
-- database and vitest runs their files in parallel, so the window leaks into whatever else is
-- running. Deferring has neither problem: `SET CONSTRAINTS` is scoped to the transaction that
-- issues it, the fixture's rollback discards the row before any check runs, and a commit by the
-- code under test fires the deferred check and fails the test loudly. The cost is that a
-- deferrable constraint cannot use the same index-lookup shortcut as a non-deferrable one on some
-- plans, and a violation surfaces at COMMIT rather than at the statement — but only for a
-- transaction that explicitly deferred it, which normal Flow writes never do.
-- ---------------------------------------------------------------------------

-- ---------------------------------------------------------------------------
-- wv_flow_connection — configured source instance
-- ---------------------------------------------------------------------------
CREATE TABLE wv_flow_connection (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    app_id varchar(128) NOT NULL,
    name varchar(128) NOT NULL,
    source_type varchar(40) NOT NULL,
    config text NOT NULL,
    status varchar(20) NOT NULL DEFAULT 'active',
    last_test_at timestamptz,
    last_test_success boolean,
    last_test_error text,
    auth_status varchar(20) NOT NULL DEFAULT 'ok',
    requires_reauth boolean NOT NULL DEFAULT false,
    authorized_by varchar(128),
    authorized_at timestamptz,
    last_auth_error text,
    created_at timestamptz NOT NULL DEFAULT now(),
    created_by varchar(128) NOT NULL,
    updated_at timestamptz NOT NULL DEFAULT now(),
    updated_by varchar(128) NOT NULL,
    CONSTRAINT wv_flow_connection_u1 UNIQUE (app_id, name),
    -- Target for the composite references from wv_flow_stream and wv_flow_run.
    CONSTRAINT wv_flow_connection_u2 UNIQUE (id, app_id),
    CONSTRAINT wv_flow_connection_ck_status
        CHECK (status IN ('active', 'disabled', 'error')),
    CONSTRAINT wv_flow_connection_ck_auth_status
        CHECK (auth_status IN ('ok', 'unauthorized', 'expired', 'error'))
);

-- `source_type` is deliberately NOT constrained. `FlowConnectorType` is the set this BUILD ships,
-- and `isRegisteredFlowConnectorType` already refuses an unknown one at every entry point. Pinning
-- it in the schema would mean a migration for every new connector, and — worse — would make a
-- database written by a newer build unreadable by an older one during a rolling deploy.

CREATE INDEX wv_flow_connection_n1 ON wv_flow_connection(app_id);
CREATE INDEX wv_flow_connection_n2 ON wv_flow_connection(source_type);

-- ---------------------------------------------------------------------------
-- wv_flow_stream — one syncable object/table/endpoint
-- ---------------------------------------------------------------------------
-- `status` (draft/active/archived) exists because §13.5 makes read identity immutable:
-- you do not edit a stream's read, you duplicate the stream and archive the old one.
-- "Archived" is expressible in neither `enabled` nor `schedule_status`. Overloading `enabled`
-- would conflate "an operator paused this" with "this stream was superseded by a duplicate" —
-- exactly the distinction §9's health view has to render, because the first is a setting an
-- operator can undo from the row and the second is a terminal state. The vocabulary and shape
-- deliberately match wv_flow_mapping.status, so the two tables read as one idea rather than two.
--
-- DEFAULT 'active' + NOT NULL, and the column is only ever written by `duplicateFlowStream`
-- (raw SQL, under the stream row lock). `FlowStreamsDS` declares the attribute `update: false`,
-- so no DataSource write can reach 'archived' — the same single-door arrangement
-- wv_flow_mapping.status / `activateFlowMapping` uses.
-- ---------------------------------------------------------------------------
CREATE TABLE wv_flow_stream (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    connection_id uuid NOT NULL,
    app_id varchar(128) NOT NULL,
    name varchar(256) NOT NULL,
    enabled boolean NOT NULL DEFAULT true,
    status varchar(20) NOT NULL DEFAULT 'active',
    flow_mode varchar(20) NOT NULL,
    primary_key_fields jsonb NOT NULL,
    cursor_config jsonb,
    selected_fields jsonb,
    source_schema jsonb,
    batch_size integer NOT NULL DEFAULT 1000,
    delete_config jsonb,
    target_kind varchar(20) NOT NULL DEFAULT 'staging',
    target_name varchar(128),
    schedule_cron varchar(64),
    schedule_timezone varchar(64) DEFAULT 'America/New_York',
    schedule_status varchar(20) NOT NULL DEFAULT 'active',
    next_run_at timestamptz,
    settings jsonb,
    created_at timestamptz NOT NULL DEFAULT now(),
    created_by varchar(128) NOT NULL,
    updated_at timestamptz NOT NULL DEFAULT now(),
    updated_by varchar(128) NOT NULL,
    -- Ownership edge: deleting a connection cleans up its streams.
    CONSTRAINT wv_flow_stream_fk1
        FOREIGN KEY (connection_id, app_id) REFERENCES wv_flow_connection(id, app_id)
        ON DELETE CASCADE
        DEFERRABLE INITIALLY IMMEDIATE,
    -- Target for the composite references from mapping, run, cursor, error, staging and audit.
    CONSTRAINT wv_flow_stream_u2 UNIQUE (id, app_id),
    -- Target for `wv_flow_run_fk1`, which carries `connection_id` so a run cannot claim a
    -- connection other than the one its stream belongs to. `id` is the primary key, so this triple
    -- is unique by construction: the index buys the reference, not a new guarantee.
    CONSTRAINT wv_flow_stream_u3 UNIQUE (id, app_id, connection_id),
    CONSTRAINT wv_flow_stream_ck_status
        CHECK (status IN ('active', 'archived')),
    CONSTRAINT wv_flow_stream_ck_flow_mode
        CHECK (flow_mode IN ('full_refresh', 'incremental')),
    CONSTRAINT wv_flow_stream_ck_target_kind
        CHECK (target_kind IN ('staging', 'registered_target')),
    CONSTRAINT wv_flow_stream_ck_schedule_status
        CHECK (schedule_status IN ('active', 'paused')),
    -- §2.3 / `assertIncrementalHasCursor`: an incremental stream with no cursor config re-reads
    -- the whole source on every run while reporting itself incremental. The DS refuses it; this
    -- makes it unstorable.
    CONSTRAINT wv_flow_stream_ck_incremental_has_cursor
        CHECK (flow_mode <> 'incremental' OR cursor_config IS NOT NULL),
    -- A registered-target stream with no target name has nothing to write to.
    CONSTRAINT wv_flow_stream_ck_target_name
        CHECK (target_kind <> 'registered_target' OR target_name IS NOT NULL)
);

-- Uniqueness on (connection_id, name), scoped to LIVE streams.
--
-- A partial UNIQUE INDEX rather than a table CONSTRAINT, because a constraint cannot carry a
-- WHERE clause and an unconditional one makes duplication impossible: a duplicate reads the SAME
-- source object — that is the whole point of it — so it carries the same `name` on the same
-- `connection_id`. This keeps the guarantee that actually matters (at most one *live* stream per
-- source object per connection, which is what stops two enabled streams double-extracting from
-- the customer's system on two different cursors) while letting an archived predecessor keep its
-- name.
CREATE UNIQUE INDEX wv_flow_stream_u1 ON wv_flow_stream(connection_id, name)
    WHERE status = 'active';

CREATE INDEX wv_flow_stream_n1 ON wv_flow_stream(connection_id);

-- Scheduler poll target — mirrors wv_workflow_schedules_n1.
CREATE INDEX wv_flow_stream_n2 ON wv_flow_stream(schedule_status, next_run_at)
    WHERE schedule_status = 'active' AND next_run_at IS NOT NULL;

-- The scheduler, the health view and the streams list all filter on `status = 'active'`, and the
-- archive surface on `status = 'archived'`. Both are selective against a table that holds tens to
-- low thousands of rows, so no index carries `status`: n1 already covers the per-connection read
-- the streams page issues, and n2 still covers the scheduler poll — the status predicate is a
-- filter on the handful of rows those indexes already return, not a new access path.

-- ---------------------------------------------------------------------------
-- wv_flow_mapping — versioned field mapping to a registered target
-- ---------------------------------------------------------------------------
CREATE TABLE wv_flow_mapping (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    stream_id uuid NOT NULL,
    app_id varchar(128) NOT NULL,
    version integer NOT NULL,
    status varchar(20) NOT NULL DEFAULT 'draft',
    target_name varchar(128) NOT NULL,
    field_mappings jsonb NOT NULL,
    transforms jsonb,
    validation_rules jsonb,
    created_at timestamptz NOT NULL DEFAULT now(),
    created_by varchar(128) NOT NULL,
    updated_at timestamptz NOT NULL DEFAULT now(),
    updated_by varchar(128) NOT NULL,
    -- Ownership edge: CASCADE.
    CONSTRAINT wv_flow_mapping_fk1
        FOREIGN KEY (stream_id, app_id) REFERENCES wv_flow_stream(id, app_id)
        ON DELETE CASCADE
        DEFERRABLE INITIALLY IMMEDIATE,
    CONSTRAINT wv_flow_mapping_u1 UNIQUE (stream_id, version),
    CONSTRAINT wv_flow_mapping_ck_status
        CHECK (status IN ('draft', 'active', 'archived'))
);

-- At most one active mapping version per stream.
CREATE UNIQUE INDEX wv_flow_mapping_u2 ON wv_flow_mapping(stream_id)
    WHERE status = 'active';

-- ---------------------------------------------------------------------------
-- wv_flow_run — one execution of one stream
-- ---------------------------------------------------------------------------
CREATE TABLE wv_flow_run (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    stream_id uuid NOT NULL,
    connection_id uuid NOT NULL,
    app_id varchar(128) NOT NULL,
    trigger_type varchar(20) NOT NULL,
    triggered_by varchar(128) NOT NULL,
    status varchar(20) NOT NULL,
    -- The mode this run ACTUALLY EXECUTED IN — see the note below.
    flow_mode varchar(20),
    queued_at timestamptz,
    started_at timestamptz,
    finished_at timestamptz,
    -- Run heartbeat: advanced in the same transaction as every batch/checkpoint commit.
    -- Stale-running recovery keys off this column, never updated_at.
    last_heartbeat_at timestamptz,
    duration_ms integer,
    scheduler_id varchar(128),
    node_id varchar(128),
    cursor_before jsonb,
    cursor_after jsonb,
    checkpoint jsonb NOT NULL DEFAULT '{}'::jsonb,
    rows_read integer NOT NULL DEFAULT 0,
    rows_staged integer NOT NULL DEFAULT 0,
    rows_upserted integer NOT NULL DEFAULT 0,
    rows_deleted integer NOT NULL DEFAULT 0,
    rows_rejected integer NOT NULL DEFAULT 0,
    error text,
    retry_count integer NOT NULL DEFAULT 0,
    max_retries integer NOT NULL DEFAULT 3,
    next_retry_at timestamptz,
    cancel_requested boolean NOT NULL DEFAULT false,
    created_at timestamptz NOT NULL DEFAULT now(),
    created_by varchar(128) NOT NULL,
    updated_at timestamptz NOT NULL DEFAULT now(),
    updated_by varchar(128) NOT NULL,
    -- Audit-trail edge: NO ACTION. A run is history, and deleting a stream out from under it
    -- would strand that history.
    --
    -- Carries `connection_id` as well, so the two references AGREE rather than merely sharing a
    -- tenant: a run naming stream S and connection C2 when S belongs to C1 satisfies every
    -- app-scoped check and is still wrong, and the per-connection concurrency cap, the
    -- per-connection run list and the run detail page all read that column. The stream's own row
    -- decides it. Safe only because `wv_flow_stream.connection_id` is immutable (`update: false`
    -- on `FlowStreamsDS`, and part of §13's read identity); were it ever mutable, this refusing
    -- the change is the correct outcome.
    CONSTRAINT wv_flow_run_fk1
        FOREIGN KEY (stream_id, app_id, connection_id)
        REFERENCES wv_flow_stream(id, app_id, connection_id)
        DEFERRABLE INITIALLY IMMEDIATE,
    CONSTRAINT wv_flow_run_fk2
        FOREIGN KEY (connection_id, app_id) REFERENCES wv_flow_connection(id, app_id)
        DEFERRABLE INITIALLY IMMEDIATE,
    -- Target for the composite references from run_step, error and record_audit.
    CONSTRAINT wv_flow_run_u2 UNIQUE (id, app_id),
    -- Target for the widened `wv_flow_error_fk1` / `wv_flow_record_audit_fk1`, which carry
    -- `stream_id` so a child cannot name a stream other than the one its run read.
    CONSTRAINT wv_flow_run_u3 UNIQUE (id, app_id, stream_id),
    CONSTRAINT wv_flow_run_ck_status
        CHECK (status IN ('queued', 'running', 'succeeded', 'partial', 'failed', 'cancelled')),
    CONSTRAINT wv_flow_run_ck_trigger_type
        CHECK (trigger_type IN ('manual', 'schedule', 'retry', 'replay')),
    -- NULLable: a run that failed before the stream row was loaded records no mode, which is
    -- correctly not evidence of anything (see `finalizeRun`).
    CONSTRAINT wv_flow_run_ck_flow_mode
        CHECK (flow_mode IS NULL OR flow_mode IN ('full_refresh', 'incremental'))
);

-- ---------------------------------------------------------------------------
-- Why wv_flow_run.flow_mode exists, and why it is nullable
-- ---------------------------------------------------------------------------
-- The staging retention sweep must have proof of a completed FULL PASS, not of any completed run.
-- Gating it on "a completed run finished inside the retention window" is mode-agnostic evidence,
-- and `wv_flow_stream.flow_mode` is freely editable (`FlowStreamsDS`) while the read-identity
-- check deliberately does NOT treat it as read identity — so flipping it does not reset
-- `wv_flow_cursor`. That left a two-edit path to permanent data loss:
--
--   1. An incremental stream's rows sit with `last_seen_at` frozen months back. That is normal
--      and correct: below the cursor high-water mark they are never re-emitted or touched.
--   2. An operator flips the stream to `full_refresh`. The cursor is untouched.
--   3. The next tick sees mode = full_refresh, no live run, and the completed-run EXISTS
--      satisfied by the last *incremental* successful run — which never made a full pass.
--   4. Everything older than the window is deleted. Flip back (or disable the stream, or let the
--      connection fail) and the cursor is still at the old high-water mark, so nothing below it
--      is ever re-read. Permanent loss.
--
-- The mode a run executed in is a property of the run, so it is recorded on the run. Chosen over
-- the cheaper `AND r.finished_at >= s.updated_at`: that couples retention to every unrelated
-- stream edit (renaming a stream would suppress retention for a window), and it still infers a
-- past run's behaviour from the stream's present state — the exact class of mistake this column
-- exists to remove.
--
-- Nullable: NULL means "we do not know what mode this run executed in". The sweep requires
-- `flow_mode = 'full_refresh'`, so NULL is not evidence and the stream is skipped until its next
-- completed run stamps a value — fail-closed, and self-healing after one run.

CREATE INDEX wv_flow_run_n1 ON wv_flow_run(stream_id, started_at DESC);
CREATE INDEX wv_flow_run_n2 ON wv_flow_run(app_id, started_at DESC);

-- Claim poller: SELECT ... FOR UPDATE SKIP LOCKED over queued/running runs.
CREATE INDEX wv_flow_run_n3 ON wv_flow_run(status, next_retry_at)
    WHERE status IN ('queued', 'running');

-- Per-connection concurrency-cap check at claim time.
CREATE INDEX wv_flow_run_n4 ON wv_flow_run(connection_id)
    WHERE status = 'running';

-- Retention's run-history sweep. Serves PRUNE_RUNS_CANDIDATE_SQL's candidate scan:
--
--     WHERE app_id = $1 AND status NOT IN ('queued','running')
--       AND finished_at IS NOT NULL AND finished_at < now() - <retention>
--     ORDER BY finished_at
--
-- n2 is (app_id, started_at DESC) and does not serve a finished_at range; retention keys on
-- finished_at because that is the column every terminal transition sets (run-flow.ts finalize,
-- claim.ts reap), while started_at stays NULL for a run cancelled before it ever started.
CREATE INDEX wv_flow_run_n5 ON wv_flow_run(app_id, finished_at);

-- ---------------------------------------------------------------------------
-- wv_flow_run_n6 — the health view's run legs. §9.3's "measure, do not guess", measured.
-- ---------------------------------------------------------------------------
-- `getFlowStreamHealth` asks wv_flow_run three questions per stream, all "newest by finished_at
-- first": the last N terminal runs (queue-wait median and consecutive-failure tail), the single
-- most recent terminal run, and the single most recent *successful* one. Neither n1
-- (stream_id, started_at DESC) nor n5 (app_id, finished_at — retention's) serves that ordering.
--
-- EXPLAIN (ANALYZE, BUFFERS), local database, 50,000 runs over 40 streams (a year of a
-- five-minute schedule), warm cache, health query returning 40 rows:
--
--   n1..n5 only ............................................ 38,233 buffers,  6.99 ms
--   + (stream_id, finished_at DESC) WHERE status IN
--     ('succeeded','partial')  [the index §9.3 guessed at] .. 35,895 buffers,  6.74 ms
--   + (stream_id, finished_at DESC), unpartial ..................  643 buffers,  1.97 ms
--   (stream_id, finished_at DESC) alone, partial one dropped ....  642 buffers,  1.94 ms
--
-- The partial index §9.3 proposed is the wrong one, and measuring is how that was found: it
-- serves only the last-*success* leg, which was never the expensive one. The dominant cost was
-- the recent-runs leg walking n5 backwards over the whole app's finished runs and discarding
-- ~800 rows per stream to find 20. The unpartial index serves all three legs, and adding the
-- partial one on top changes nothing (643 vs 642 buffers) — hence one index, not two.
--
-- An independent reviewer reproduced every conclusion on its own seed and got the same ratios
-- with different absolute numbers (241,073 -> 18,001 buffers, i.e. the partial index recovering
-- ~40% and this one ~93%). Expect the absolutes to move with the seed; the ordering does not.
CREATE INDEX wv_flow_run_n6 ON wv_flow_run(stream_id, finished_at DESC);

-- ---------------------------------------------------------------------------
-- The health view's open-errors leg needed no index — the QUERY was wrong.
--
-- §9.3 specifies `openErrors` as a per-stream count against wv_flow_error_n2
-- (stream_id, status, created_at DESC). Written as a `GROUP BY stream_id` over the app it cannot
-- use that index at all — n2 leads on stream_id and a group-by supplies no equality on it — so
-- the planner sequentially scans the whole error table, every four seconds while anything runs.
--
-- Same 40 streams, plus 500,000 wv_flow_error rows for the app (10,000 open, 250 per stream —
-- deliberately pessimistic for the lateral), best of three, warm:
--
--   leg shape                         buffers    time    error-table node
--   GROUP BY over the app             21,816    41.4 ms  Seq Scan (whole table)
--   LATERAL inside a joined CTE      423,115   149.1 ms  Index Scan n2, loops=1600  <- worse still
--   LATERAL inline in the final FROM  27,967    18.6 ms  Index Scan n2, loops=40    <- shipping
--
-- The middle row is why the fix is written the way it is: as a CTE joined back on stream_id, the
-- lateral was re-executed once per (stream x stream) pair, because the planner did not
-- materialise a leg it had costed at one row. Correlating it directly in the final FROM makes it
-- run once per output row. The first attempt at this fix was that middle row.
--
-- On this seed the inline lateral's raw buffer count is slightly ABOVE the GROUP BY's, because
-- 250 open errors per stream is a lot of index entries to count and the run legs dominate either
-- way. The reason to prefer it is not the constant, it is the slope. Adding a second, unrelated
-- app's 500,000 resolved errors — rows this query never asks about:
--
--   GROUP BY over the app ....... 21,816 -> 32,102 buffers, 41.4 -> 60.0 ms   (+47% / +45%)
--   LATERAL inline .............. 27,967 -> 27,967 buffers, 18.6 -> 18.4 ms   (unchanged)
--
-- The GROUP BY's cost is a function of every error row ever recorded, resolved ones and other
-- apps' included; the lateral's is a function of the open errors of the streams on the page.
--
-- WHERE THIS CHOICE STOPS PAYING, stated so nobody has to rediscover it. Holding the table at
-- 1,000,000 rows and varying only how many are OPEN (a reviewer's independent seed):
--
--   open errors per stream      GROUP BY      inline LATERAL
--   250 ....................... 16.1 ms       14.4 ms
--   2,500 ..................... 75.2 ms       27.7 ms
--   25,000 .................... 116.3 ms     193.9 ms   <- the GROUP BY wins here
--
-- Past roughly 10,000 open errors per stream, counting them one stream at a time through an index
-- costs more than one sequential pass. That regime is not hypothetical: §14.12 records that
-- nobody works the error backlog, errors are written `open`, and only retention prunes them — so
-- "almost everything is open" is the default trajectory rather than a corner. What makes the
-- lateral still the right default is that the health view renders a COUNT: an operator staring at
-- 25,000 open errors on one stream has a problem this page cannot help with, and §11's grouped
-- error band is the surface that should own the aggregate at that scale. If a deployment ever
-- gets there, the fix is a partial index on (stream_id) WHERE status = 'open', or caching the
-- count — not reverting to a full scan. Re-measure before changing it.
-- ---------------------------------------------------------------------------

-- ---------------------------------------------------------------------------
-- wv_flow_run_step — coarse phase-level detail within a run
-- ~5 rows per run (connect, prepare, extract_stage_batches, advance_cursor, finalize)
-- — not one row per batch.
-- ---------------------------------------------------------------------------
CREATE TABLE wv_flow_run_step (
    id bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    run_id uuid NOT NULL,
    app_id varchar(128) NOT NULL,
    seq integer NOT NULL,
    step_type varchar(30) NOT NULL,
    status varchar(20) NOT NULL,
    started_at timestamptz,
    finished_at timestamptz,
    duration_ms integer,
    row_count integer,
    detail jsonb,
    error text,
    -- Ownership edge: CASCADE.
    CONSTRAINT wv_flow_run_step_fk1
        FOREIGN KEY (run_id, app_id) REFERENCES wv_flow_run(id, app_id)
        ON DELETE CASCADE
        DEFERRABLE INITIALLY IMMEDIATE,
    -- `reconcile` is §2.3's opt-in snapshot reconciliation for full scans; `replay_apply` is
    -- §8.4's replay pass.
    CONSTRAINT wv_flow_run_step_ck_step_type
        CHECK (step_type IN ('connect', 'prepare', 'extract_stage_batches', 'replay_apply',
                             'advance_cursor', 'reconcile', 'finalize')),
    CONSTRAINT wv_flow_run_step_ck_status
        CHECK (status IN ('running', 'succeeded', 'failed', 'skipped'))
);

CREATE INDEX wv_flow_run_step_n1 ON wv_flow_run_step(run_id, seq);

-- ---------------------------------------------------------------------------
-- wv_flow_cursor — current incremental position per stream (one row per stream)
-- Advanced transactionally with the staging write of each batch.
-- Admin "reset cursor" = delete the row.
-- ---------------------------------------------------------------------------
-- `read_identity` persists the connector-derived identity of the read the cursor is a position
-- within. A stored cursor is a position inside ONE resolved read: one source object, one set of
-- order fields, reached through one connection. `STREAM_READ_IDENTITY`
-- (src/lib/flow/stream-read-identity.ts) guards that at SAVE time, over one row type, from a
-- hand-maintained classification — and it missed six times (cursor_config, primaryKeyFields,
-- name, settings, the preview/read seam, and connection config, which it cannot see at all
-- because it fingerprints a stream row and a connection is a different row).
--
-- This column moves the check to RUN time, at the point of use. `FlowConnector.readIdentity()`
-- derives a stable string from the connector's OWN resolved read plan (Postgres:
-- host/port/database/schema.table/order fields; Workday: report origin+path/incremental
-- parameter/cursor field). It is stamped on every `writeFlowCursor`, and `resolveRunStartCursor`
-- refuses a cursor whose stored identity differs from the recomputed one — whatever changed it,
-- and through whatever door: a DS edit, a raw SQL UPDATE, a future bulk-edit action, or a
-- connection-config change no stream-row fingerprint could ever observe.
--
-- NULLABLE, and NULL is never treated as a mismatch (that would reset every cursor written before
-- the check existed); it is simply stamped on the next write. `text` rather than a hash: the
-- value is short, is never indexed, and being able to read it directly is worth more than the
-- bytes when an operator is asking why a cursor reset.
-- ---------------------------------------------------------------------------
CREATE TABLE wv_flow_cursor (
    stream_id uuid PRIMARY KEY,
    app_id varchar(128) NOT NULL,
    cursor jsonb NOT NULL,
    read_identity text,
    last_run_id uuid,
    updated_at timestamptz NOT NULL DEFAULT now(),
    -- Ownership edge: CASCADE.
    CONSTRAINT wv_flow_cursor_fk1
        FOREIGN KEY (stream_id, app_id) REFERENCES wv_flow_stream(id, app_id)
        ON DELETE CASCADE
        DEFERRABLE INITIALLY IMMEDIATE
);

COMMENT ON COLUMN wv_flow_cursor.read_identity IS
  'Connector-derived identity of the read this cursor is a position within (FlowConnector.readIdentity). NULL = written before this column existed; stamped on the next cursor write. A recomputed value that differs makes the cursor unusable and the next run reads from the beginning.';

-- ---------------------------------------------------------------------------
-- wv_flow_error — record- and run-level errors (masked; never raw payloads/secrets)
-- ---------------------------------------------------------------------------
-- §9.2 / §8.4 — `record_hash` records which VERSION of a record a failure was about.
--
-- Staging is upsert-only: `wv_flow_staging_record` holds exactly one row per
-- (stream_id, source_record_id), and a later extract overwrites the earlier `raw`.
-- `replayFlowRecords` selects staging rows by `source_record_id` alone, so when version A failed
-- and version B was extracted afterwards, replaying A's error actually reprocessed B — silently,
-- and reported as a replay of the original failure.
--
-- The version that failed cannot be recovered (its `raw` is gone the moment it was overwritten),
-- so this column does not make replay historical. What it does is make the substitution VISIBLE:
-- replay compares the hash recorded here against the staging row's current hash and reports how
-- many records it reprocessed at a newer version than the one that failed.
--
-- NULLable, and NULL is meaningful rather than a gap: a record rejected BEFORE it reached staging
-- (an oversized record, a `prepareStagingRows` rejection) never had a hash to record. This mirrors
-- `wv_flow_record_audit`, where an `op = 'reject'` row carries a NULL `record_hash` for exactly
-- the same reason.
--
-- No index on it: the column is read one error row at a time during replay, always alongside a
-- `source_record_id` lookup that is already indexed.
-- ---------------------------------------------------------------------------
CREATE TABLE wv_flow_error (
    id bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    run_id uuid NOT NULL,
    stream_id uuid NOT NULL,
    app_id varchar(128) NOT NULL,
    scope varchar(20) NOT NULL,
    source_record_id varchar(256),
    error_code varchar(64),
    message text NOT NULL,
    detail jsonb,
    record_hash varchar(64),
    status varchar(20) NOT NULL DEFAULT 'open',
    created_at timestamptz NOT NULL DEFAULT now(),
    -- Audit-trail edges: NO ACTION on both.
    --
    -- The run reference carries `stream_id`, so an error cannot be attributed to a run of one
    -- stream while pointing at another. `replayFlowRecords` selects by `stream_id`, so that
    -- disagreement replays a different stream's records.
    CONSTRAINT wv_flow_error_fk1
        FOREIGN KEY (run_id, app_id, stream_id)
        REFERENCES wv_flow_run(id, app_id, stream_id)
        DEFERRABLE INITIALLY IMMEDIATE,
    CONSTRAINT wv_flow_error_fk2
        FOREIGN KEY (stream_id, app_id) REFERENCES wv_flow_stream(id, app_id)
        DEFERRABLE INITIALLY IMMEDIATE,
    CONSTRAINT wv_flow_error_ck_scope
        CHECK (scope IN ('connection', 'extract', 'record_transform', 'record_validation',
                         'record_write', 'internal')),
    CONSTRAINT wv_flow_error_ck_status
        CHECK (status IN ('open', 'resolved', 'replayed', 'ignored'))
);

COMMENT ON COLUMN wv_flow_error.record_hash IS
    'wv_flow_staging_record.record_hash as it was when this error was recorded. NULL for records rejected before they reached staging. Replay compares it against the current staging hash to report records reprocessed at a newer version.';

CREATE INDEX wv_flow_error_n1 ON wv_flow_error(run_id);
CREATE INDEX wv_flow_error_n2 ON wv_flow_error(stream_id, status, created_at DESC);

-- Deliberately NO index on wv_flow_error(created_at): the retention job purges error rows by
-- run_id (as children of the run being pruned), which n1 already serves — it never does a global
-- age-based error sweep.

-- ---------------------------------------------------------------------------
-- wv_flow_error_n3 — §11's grouped error band. §11.3's "EXPLAIN the grouped form before adding
-- anything; do not add an index speculatively", measured.
-- ---------------------------------------------------------------------------
-- `getFlowErrorGroups` (src/lib/server/actions/flow.ts, FLOW_ERROR_GROUPS_SQL) aggregates
-- wv_flow_error by (stream_id, scope, error_code, detail->>'column') under
-- `app_id = $1 AND status = $2`. Its PRIMARY caller is §9's health page, which mounts the band
-- unscoped and app-wide (§14.12), on a page that polls every four seconds while any run is in
-- flight. n1 is (run_id) and n2 leads on a column an app-wide aggregate supplies no equality for.
--
-- EXPLAIN (ANALYZE, BUFFERS), local database, best of three, warm. Seed: 500,000 wv_flow_error
-- rows for the measured app (10,000 `open`) over 40 streams, plus a second app's 200,000 resolved
-- rows — rows this query never asks about, present to expose the slope. Three error codes x five
-- columns x three record scopes, so the aggregate produces 240 real groups rather than one.
--
--   query form                                    buffers    time     error-table node
--   unscoped (whole app, status='open')            44,799   57.9 ms   Parallel Seq Scan
--   unscoped, + THIS INDEX                         10,979    8.9 ms   Bitmap Index Scan
--   unscoped, + partial (app_id) WHERE open        10,977    8.0 ms   Bitmap Index Scan
--   scoped to one stream (#streamId=)                 280    0.36 ms  Bitmap Index Scan n2
--   scoped to one run (#runId=)                       429    1.9 ms   Bitmap Index Scan n1
--
-- So: the two scoped forms were already served and get nothing here. The unscoped form was a
-- parallel sequential scan of the entire table — every app's rows, every resolved row — and its
-- cost is therefore a function of retention rather than of what the band displays.
--
-- WHY THE UNPARTIAL INDEX, given the partial one measured a hair faster (8.0 vs 8.9 ms, inside
-- this seed's noise): coverage, not planning. `getFlowErrorGroups` binds the status as a
-- parameter and accepts any `FlowErrorStatus`. A partial index on WHERE status = 'open' serves
-- one of the four; (app_id, status) serves all four, for a difference the open form cannot feel.
--
-- That is the whole argument. Nothing else about planner behaviour is asserted here, deliberately.
-- Two earlier drafts of this comment each stated a mechanism confidently and each was wrong — the
-- first claimed the generic-plan hazard bites this call path today (it does not; the statement is
-- issued unnamed and is always custom-planned), the second claimed both indexes fall back to a
-- sequential scan under a generic plan (measured on a temp table, which Postgres never scans in
-- parallel — on a permanent one they differ). A migration comment is the artefact a maintainer
-- trusts most and re-derives least, so it carries the measurement above and the coverage reason,
-- and no theory.
--
-- WHAT IT COSTS. One more btree on wv_flow_error: an entry per inserted error row (bounded by
-- MAX_ERRORS_PER_RUN = 1000 per run), and one re-index per triage transition, on two
-- low-cardinality varchar columns. wv_flow_error is write-once-then-occasionally-retriaged, so
-- this is the cheap side of the trade.
--
-- Re-measure before changing it. The seed script is not checked in; the shape is 40 streams x
-- 12,500 rows with one row in 50 left `open`, which is the pessimistic direction (§14.12 records
-- that nobody works the backlog, so "mostly open" is the real trajectory and makes this index's
-- selectivity worse, not better).
CREATE INDEX wv_flow_error_n3 ON wv_flow_error(app_id, status);

-- ---------------------------------------------------------------------------
-- wv_flow_staging_record — raw landed records
--
-- Semantics: latest raw state per source record, NOT an append-only version history.
-- The unique (stream_id, source_record_id) key is the ON CONFLICT target for the
-- engine's multi-row INSERT ... ON CONFLICT DO UPDATE, keeping re-extraction idempotent
-- and storage bounded. Historical raw versions, if ever required, belong in a separate
-- per-stream opt-in wv_flow_staging_record_version table rather than a change here.
--
-- Single unpartitioned table by decision: revisit partitioning only when a real stream
-- exceeds ~10M staging records or the table exceeds ~50GB in a deployment.
-- ---------------------------------------------------------------------------
-- TWO CLOCKS, AND THEY MEAN DIFFERENT THINGS. `extracted_at` is written only on the
-- insert/content-change path of `writeStagingBatch`; the hash-skip path updates
-- `last_seen_run_id` and nothing else. So `extracted_at` means "when this record's CONTENT last
-- changed", NOT "when we last saw this record at the source".
--
-- Retention must sweep on `last_seen_at`, which is set on BOTH write paths. Sweeping on
-- `extracted_at` deletes records that runs are still seeing, and for an incremental stream —
-- which reads strictly above its cursor high-water mark — such a record is never re-emitted, so
-- the deletion is permanent unless the source row changes again or an operator resets the cursor.
-- A full refresh that keeps seeing a record keeps it alive.
--
-- `last_seen_at` is nullable with no default: a row of unknown age must never be swept, and the
-- sweep's `last_seen_at IS NOT NULL` predicate makes NULL mean "keep".
-- ---------------------------------------------------------------------------
CREATE TABLE wv_flow_staging_record (
    id bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    stream_id uuid NOT NULL,
    app_id varchar(128) NOT NULL,
    source_record_id varchar(256) NOT NULL,
    record_hash varchar(64) NOT NULL,
    raw jsonb NOT NULL,
    op varchar(10) NOT NULL DEFAULT 'upsert',
    first_seen_run_id uuid,
    last_seen_run_id uuid,
    status varchar(20) NOT NULL,
    extracted_at timestamptz,
    last_seen_at timestamptz,
    applied_at timestamptz,
    -- NO ACTION: staging outlives a stream's deletion by design (requirement C: streams are
    -- soft-disabled, never deleted).
    CONSTRAINT wv_flow_staging_record_fk1
        FOREIGN KEY (stream_id, app_id) REFERENCES wv_flow_stream(id, app_id)
        DEFERRABLE INITIALLY IMMEDIATE,
    CONSTRAINT wv_flow_staging_record_ck_op
        CHECK (op IN ('upsert', 'delete')),
    CONSTRAINT wv_flow_staging_record_ck_status
        CHECK (status IN ('staged', 'applied', 'rejected', 'skipped'))
);

-- ON CONFLICT target for the staging upsert.
CREATE UNIQUE INDEX wv_flow_staging_record_u1
    ON wv_flow_staging_record(stream_id, source_record_id);

CREATE INDEX wv_flow_staging_record_n1 ON wv_flow_staging_record(stream_id, status);
CREATE INDEX wv_flow_staging_record_n2 ON wv_flow_staging_record(last_seen_run_id);

-- Staging retention sweep. Serves the candidate scan inside PRUNE_STAGING_SQL, which sweeps one
-- stream at a time (it holds that stream's wv_flow_stream row lock for the batch):
--
--     WHERE app_id = $1 AND stream_id = $2
--       AND last_seen_at IS NOT NULL AND last_seen_at < now() - <retention>
--     ORDER BY last_seen_at
--     LIMIT $4
--
-- (equality, equality, range) in exactly that order: app_id first because every Flow delete is
-- tenant-scoped first, then stream_id, with last_seen_at as the range/ordering column so the
-- batch LIMIT is satisfied straight from the index. u1 and n1 carry neither timestamp.
CREATE INDEX wv_flow_staging_record_n3 ON wv_flow_staging_record(app_id, stream_id, last_seen_at);

-- Run-history pruning: the lineage anti-join. A run is only prunable when no surviving staging
-- row still points at it. That guard is two NOT EXISTS clauses (kept separate rather than OR'd
-- so each can use its own index):
--
--     NOT EXISTS (SELECT 1 FROM wv_flow_staging_record s WHERE s.last_seen_run_id  = r.id)
--     NOT EXISTS (SELECT 1 FROM wv_flow_staging_record s WHERE s.first_seen_run_id = r.id)
--
-- last_seen_run_id is covered by n2; without this one the second clause degenerates into a seq
-- scan of the largest Flow table on every retention tick.
CREATE INDEX wv_flow_staging_record_n4 ON wv_flow_staging_record(first_seen_run_id);

-- ---------------------------------------------------------------------------
-- wv_flow_record_audit — §3.10 optional per-record lineage, opt-in per stream
-- ---------------------------------------------------------------------------
-- Answers "which run wrote which target row" for a registered-target stream. Registered-target
-- upserts are raw SQL for batch efficiency (§9.3), so the DataSource lifecycle hooks and wv_audit
-- do not fire for them; wv_flow_run's counters plus this table are the audit trail instead.
--
-- OFF by default. A stream opts in with settings.recordAudit = true, because this is one row per
-- record per run: for a high-volume stream wv_flow_staging_record (which already carries
-- first_seen_run_id / last_seen_run_id / status / applied_at) answers most lineage questions at a
-- fraction of the write cost.
--
-- Rows are written inside the same batch transaction as the target write they describe, so an
-- audit row exists if and only if the write it records committed.
--
-- op semantics (src/lib/flow/types.ts FlowRecordAuditOp):
--   insert — no target row with this primary key existed; the run created it.
--   update — a target row existed and the run applied this record to it. Includes the case where
--            every mapped column already held the same value: the upsert's IS DISTINCT FROM guard
--            deliberately writes nothing then, and the record was still applied.
--   delete — the run removed the target row (registered target mode 'upsert+delete').
--   reject — transform/validation/write refused the record; nothing was written to the target.
--            target_pk is '{}' and record_hash is NULL, because neither is known for a record that
--            never produced a valid key.
-- ---------------------------------------------------------------------------
CREATE TABLE wv_flow_record_audit (
    id bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    run_id uuid NOT NULL,
    stream_id uuid NOT NULL,
    app_id varchar(128) NOT NULL,
    source_record_id varchar(256) NOT NULL,
    target_name varchar(128) NOT NULL,
    target_pk jsonb NOT NULL,
    op varchar(10) NOT NULL,
    record_hash varchar(64),
    created_at timestamptz NOT NULL DEFAULT now(),
    -- Ownership edges: CASCADE on both.
    --
    -- The run reference carries `stream_id` for the same reason as `wv_flow_error_fk1`, and it
    -- matters more here: this is the lineage table, so a disagreement is a false answer to "what
    -- happened to this record".
    CONSTRAINT wv_flow_record_audit_fk1
        FOREIGN KEY (run_id, app_id, stream_id)
        REFERENCES wv_flow_run(id, app_id, stream_id)
        ON DELETE CASCADE
        DEFERRABLE INITIALLY IMMEDIATE,
    CONSTRAINT wv_flow_record_audit_fk2
        FOREIGN KEY (stream_id, app_id) REFERENCES wv_flow_stream(id, app_id)
        ON DELETE CASCADE
        DEFERRABLE INITIALLY IMMEDIATE,
    CONSTRAINT wv_flow_record_audit_ck_op
        CHECK (op IN ('insert', 'update', 'delete', 'reject'))
);

-- §3.10's index: "what happened to this source record, most recent first".
CREATE INDEX wv_flow_record_audit_n1
    ON wv_flow_record_audit(stream_id, source_record_id, created_at DESC);

-- Run-scoped read for the run detail UI, and the access path a retention sweep would use.
CREATE INDEX wv_flow_record_audit_n2 ON wv_flow_record_audit(run_id);

-- ---------------------------------------------------------------------------
-- RBAC — flow_admin role
-- ---------------------------------------------------------------------------
INSERT INTO wv_roles(role_code, role_name, description, created_at, created_by, updated_at,
    updated_by, start_date, app_id)
VALUES
    ('flow_admin', 'Flow Admin', 'Wayvo Flow administrator role', NOW(),
        'system', NOW(), 'system', NOW(), 'core')
ON CONFLICT (role_code) DO NOTHING;
