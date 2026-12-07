-- Migration: 20260815_flow_connection_targets.sql
-- requires-feature: flow

-- Wayvo Flow: replace the code target registry with **target connections**.
--
-- A target is now a (connection, schema, table) triple resolved at RUN TIME against the target
-- database's own catalogue, controlled by grants on the target role — not a `registerFlowTarget`
-- literal compiled into the build. `wv_flow_stream.target_kind` goes from
-- `staging | registered_target` to `staging | connection_target`.
--
-- ## Why this is one file
--
-- This landed as several migrations while the branch was in flight — the kind and the connection
-- opt-in, then the two columns naming the destination, then narrowing the kind, then the two DDL
-- grants (sections 1b and 4). They are consolidated here, before release, for the same reason
-- `20260806_flow_framework.sql` consolidated the build's nine: nothing has shipped, so the
-- intermediate states are of no interest to anyone, and one file is far easier to read than several
-- that widen a CHECK and then narrow it again.
--
-- Editing this file after it has been applied is what `run-migrations.ts`'s checksum comparison
-- refuses, so a consolidation like this one is only free while the branch is unreleased — and it
-- still has to be reconciled by hand on every database that already ran the folded-in file (update
-- the stored checksum, drop the folded-in row). After release, add a new file instead.
--
-- The ORDER below is not cosmetic. The UPDATE must run before the kind is narrowed, and the columns
-- must exist before the CHECK that references them.

-- ---------------------------------------------------------------------------
-- 1. The connection's admin opt-in
-- ---------------------------------------------------------------------------

-- One of the two things that replaced the registry (grants on the target role are the other). It is
-- deliberately a separate act from authoring a stream: whoever administers the database decides
-- which connections may be written to at all.
ALTER TABLE wv_flow_connection
  ADD COLUMN usable_as_target boolean NOT NULL DEFAULT false;

COMMENT ON COLUMN wv_flow_connection.usable_as_target IS
  'Admin opt-in: may a stream write to a table on this connection. Set deliberately and separately from stream authoring — this is the control that replaced the code target registry.';

-- ---------------------------------------------------------------------------
-- 1b. The connection's DDL grant — strictly larger than writing rows
-- ---------------------------------------------------------------------------

-- `usable_as_target` above permits writing ROWS into a relation that already exists. This permits
-- changing what relations exist and what shape they have: generating a stream's target table, and
-- the unattended `ALTER TABLE … ADD COLUMN` that `wv_flow_stream.alter_target_table` (section 4)
-- authorises during a scheduled run. A role that may INSERT into a mirror is not thereby a role that
-- may reshape it, so it is a second, separate act.
--
-- ## Why the grant is on the connection
--
-- "May Flow issue DDL against this database at all" is a property of this connection's role and of
-- whoever administers that database — not of any one stream, and not of whoever happens to be
-- authoring one. `FlowConnectionsDS` and `FlowStreamsDS` share the same `admin | flow_admin` access
-- today, so this is friction and a kill switch rather than a privilege boundary; it is placed here
-- before those roles split, because moving a permission across an object boundary afterwards means
-- choosing between silently revoking a grant somebody made and silently making one nobody did.
--
-- The two stream-level controls keep the distinction they already carry — an operator pressing Save
-- (attended) versus standing permission for a scheduled run (unattended) — and now live INSIDE this
-- grant rather than beside it. `generateFlowTargetTable` refuses without it, and
-- `decideFlowTargetDrift` refuses the unattended ALTER without it.
--
-- ## Why the default is the point
--
-- Every existing row comes out of this migration with the grant OFF, and so does every row inserted
-- afterwards by anything that does not name the column — a backfill, a repair script, a DBA at a
-- psql prompt. `FlowConnectionsDS`'s attribute default is a separate claim about the one door a UI
-- reaches, asserted separately, because neither default covers for the other.

ALTER TABLE wv_flow_connection
  ADD COLUMN allow_schema_changes boolean NOT NULL DEFAULT false;

-- The prose below deliberately does not spell the two-word DDL keyword for creating a relation:
-- `reserved-tables.test.ts` scans this directory for it to prove every table core creates is in a
-- reserved namespace, and it strips `--` comments but not string literals — so the phrase inside one
-- reads to that scan as a table this migration creates. Same trap that test documents for
-- `20260813_command_center.sql`.
COMMENT ON COLUMN wv_flow_connection.allow_schema_changes IS
  'Admin opt-in: may Flow run DDL against this connection''s database — generating a stream''s target table, and the unattended ALTER TABLE ... ADD COLUMN that wv_flow_stream.alter_target_table authorises on a scheduled run. Separate from usable_as_target, which only permits writing rows. Off by default; unticking it stops schema changes on every stream targeting this connection at the next run.';

-- Permitting schema changes on a connection no stream may write to is not a narrower grant, it is a
-- meaningless one: nothing reads it, and a row carrying it reads — to whoever next inspects it — as
-- a connection Flow may issue DDL against. That is the one property a security flag must not have.
-- The same shape, and the same reasoning, as `wv_flow_stream_ck_alter_target_table` in section 4.
--
-- Refused in the database as well as in `FlowConnectionsDS.assertSchemaChangesImpliesTarget`, per
-- §2.3.2: the application check answers the person who ticked the box in a sentence, and the
-- constraint answers every other door. Neither is a substitute for the other.
--
-- The `allow_schema_changes = false` disjunct is load-bearing: without it this reads "every
-- connection must be a target" and every source-only connection becomes unstorable.
ALTER TABLE wv_flow_connection
  ADD CONSTRAINT wv_flow_connection_ck_allow_schema_changes
  CHECK (allow_schema_changes = false OR usable_as_target = true);

-- ---------------------------------------------------------------------------
-- 2. Where a connection_target stream writes
-- ---------------------------------------------------------------------------

ALTER TABLE wv_flow_stream
    ADD COLUMN target_connection_id uuid,
    ADD COLUMN target_schema varchar(63);

COMMENT ON COLUMN wv_flow_stream.target_connection_id IS
    'The connection this stream writes to, for target_kind = connection_target. Must carry usable_as_target.';
COMMENT ON COLUMN wv_flow_stream.target_schema IS
    'Schema on the target connection the target table must resolve in. NULL means public — the engine''s default.';

-- Tenant-consistent, exactly like `wv_flow_stream_fk1`: a stream may only target a connection in its
-- own app. `getFlowConnection` re-checks `app_id` on the read the engine actually performs, so this
-- is the structural half of the same guarantee rather than the only one.
--
-- NO ACTION (the default), NOT CASCADE. `fk1` cascades because it is an *ownership* edge — a stream
-- without its source connection is meaningless. This edge is a reference: deleting the connection a
-- stream writes *to* must not delete a stream that reads from somewhere else entirely.
ALTER TABLE wv_flow_stream
    ADD CONSTRAINT wv_flow_stream_fk2
    FOREIGN KEY (target_connection_id, app_id) REFERENCES wv_flow_connection(id, app_id)
    DEFERRABLE INITIALLY IMMEDIATE;

-- The same shape as `wv_flow_stream_ck_target_name` for the registered kind: a connection target
-- with no connection or no table name has nothing to write to, and the engine's terminal refusal is
-- a worse place to learn that than the write that stored it.
ALTER TABLE wv_flow_stream
    ADD CONSTRAINT wv_flow_stream_ck_target_connection
    CHECK (target_kind <> 'connection_target'
           OR (target_connection_id IS NOT NULL AND target_name IS NOT NULL));

CREATE INDEX wv_flow_stream_n3 ON wv_flow_stream(target_connection_id)
    WHERE target_connection_id IS NOT NULL;

-- ---------------------------------------------------------------------------
-- 3. Retire `registered_target`
-- ---------------------------------------------------------------------------

-- No deployment registers a target that outlives this migration: the public `@wayvo-ai/core/flow`
-- export had no consumers, and core's own two registrations were `NODE_ENV !== 'production'`-gated
-- demo fixtures (the Workday Get_Workers target and the self-test harness), both deleted by the
-- same change that adds this file.
--
-- So a surviving `registered_target` row necessarily names a target NO BUILD REGISTERS ANY MORE.
-- Converting it to `staging` is the only coherent outcome: the alternative is a stream that fails
-- at run preparation, forever, with nothing an operator can do to fix it. A dev database that ran
-- the demo fixtures will have such rows and this is exactly what they need.
--
-- MUST precede the narrowed CHECK below — otherwise the constraint is rejected by the very rows it
-- exists to retire.
UPDATE wv_flow_stream SET target_kind = 'staging' WHERE target_kind = 'registered_target';

-- The constraint keeps its established name, `wv_flow_stream_ck_target_kind` — the one
-- `20260806_flow_framework.sql` created. Adding a differently-named CHECK would leave BOTH in
-- place, and the original still permits `registered_target`, so the narrowing would be a silent
-- no-op. `flow-constraints-live-sql` asserts the live value set equals `Object.values(FlowTargetKind)`
-- and catches exactly that; an earlier draft of this work used an invented name twice and was
-- caught by that test both times.
ALTER TABLE wv_flow_stream DROP CONSTRAINT IF EXISTS wv_flow_stream_ck_target_kind;
ALTER TABLE wv_flow_stream
  ADD CONSTRAINT wv_flow_stream_ck_target_kind
  CHECK (target_kind IN ('staging', 'connection_target'));

-- Not touched here, deliberately: `wv_flow_stream_ck_target_name` (from the base migration) reads
-- `target_kind <> 'registered_target' OR target_name IS NOT NULL`, which is now permanently
-- satisfiable and therefore vacuous. It is harmless — `wv_flow_stream_ck_target_connection` above
-- covers the live case — and dropping it is a behaviour change rather than a consolidation, so it
-- belongs to whichever Flow migration comes next.

-- ---------------------------------------------------------------------------
-- 4. The per-stream opt-in for UNATTENDED DDL against the target (design §5, phase 4)
-- ---------------------------------------------------------------------------

-- Phase 4 keeps the target table following the source. Creating the relation is an explicit action
-- an operator takes while watching; what happens on a schedule, with nobody at the keyboard, is
-- **additive drift** — the source gained a column, so that night's run issues
-- `ALTER TABLE … ADD COLUMN` on the target. This column is what permits that, per stream.
--
-- So what is being granted is not "create a table". It is standing permission for **unattended DDL
-- against a database Wayvo does not own**, exercised on every run once ticked. The column is named
-- for that rather than for the statement that used to be its point.
--
-- ## Why it is in this file rather than one of its own
--
-- It shipped on this branch as two further migrations — `create_target_table`, then a rename to
-- `alter_target_table` when the design moved — and they are folded in here as **final state**, for
-- the reason the header gives for the three that preceded them: nothing has shipped, so the
-- intermediate name is of interest to nobody, and a fresh deployment should never see it at all. An
-- add-then-rename pair would make every future reader work out that the two spellings are one
-- column.
--
-- ## Why the default is the point
--
-- Every existing row must come out of this migration with the flag OFF, and so must every row
-- inserted afterwards by anything that does not name the column — a backfill, a repair script, a DBA
-- at a psql prompt. `DEFAULT false` is what says that, and `flow-alter-target-table-live-sql` inserts
-- a row omitting the column entirely to prove it. `FlowStreamsDS`'s attribute default is a
-- *separate* claim about the one door a UI reaches, asserted separately, because neither default
-- covers for the other.

ALTER TABLE wv_flow_stream
  ADD COLUMN alter_target_table boolean NOT NULL DEFAULT false;

COMMENT ON COLUMN wv_flow_stream.alter_target_table IS
  'Per-stream opt-in (design §5): Flow may issue DDL against the target connection on its own, during a scheduled run, to keep this table following the source — today that is ALTER TABLE ... ADD COLUMN for a column the source gained. Off by default: this flag is the whole of what permits unattended DDL against a customer''s database. Additive only; never DROP, never a destructive ALTER, never a data change. Meaningless for target_kind = staging, which wv_flow_stream_ck_alter_target_table refuses.';

-- Only a connection target has a relation to alter. A `staging` stream writes to
-- `wv_flow_staging_record` — a relation Flow owns, whose shape Flow's own migrations control, in
-- Wayvo's own database — so there is no customer relation for "alter it to follow the source" to be
-- about. Left unconstrained, the flag would be settable there and would read, to the next person
-- looking at the row, as a stream that may issue that DDL. That is the one property a security flag
-- must not have.
--
-- Refused in the database as well as in `FlowStreamsDS.applySharedValidation`, for the reason §2.3.2
-- gives throughout this schema: the application check answers the person who ticked the box in a
-- sentence, and the constraint answers every other door. The application check is not redundant and
-- the constraint is not a substitute for it.
--
-- The `alter_target_table = false` disjunct is load-bearing: without it this reads "every stream must
-- be a connection target" and every staging stream becomes unstorable.
--
-- `'connection_target'` is duplicated from `FlowTargetKind` in `src/lib/flow/types.ts`, exactly as
-- §2.3.2 requires and for the same reason (a constraint derived from application code at runtime
-- would be no guarantee at all). `FLOW_ALTER_TARGET_TABLE_KINDS` is the `types.ts` half and
-- `flow-constraints-live-sql` asserts the two agree.
ALTER TABLE wv_flow_stream
  ADD CONSTRAINT wv_flow_stream_ck_alter_target_table
  CHECK (alter_target_table = false OR target_kind = 'connection_target');
