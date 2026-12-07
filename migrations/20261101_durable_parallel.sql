-- Migration: 20261101_durable_parallel.sql
-- requires-feature: durable
-- Budgets have no inbound FKs: a run fence must never wait for an admission lock.
ALTER TABLE wv_durable_run ADD COLUMN IF NOT EXISTS budget_group_ids uuid[] NOT NULL DEFAULT '{}';
ALTER TABLE wv_durable_run ADD COLUMN IF NOT EXISTS ancestor_run_ids uuid[] NOT NULL DEFAULT '{}';
ALTER TABLE wv_durable_run ADD COLUMN IF NOT EXISTS leaf_group_id uuid;
ALTER TABLE wv_durable_run ADD COLUMN IF NOT EXISTS cancellation_actor jsonb;
ALTER TABLE wv_durable_step DROP CONSTRAINT wv_durable_step_kind_check;
ALTER TABLE wv_durable_step ADD CONSTRAINT wv_durable_step_kind_check CHECK (kind IN ('step','sleep','wait','invoke','parallel')) NOT VALID;
ALTER TABLE wv_durable_wait DROP CONSTRAINT wv_durable_wait_kind_check;
ALTER TABLE wv_durable_wait ADD CONSTRAINT wv_durable_wait_kind_check CHECK (kind IN ('event','child','parallel')) NOT VALID;
CREATE TABLE wv_durable_budget (
 id uuid PRIMARY KEY, app_id varchar(40) NOT NULL, scheduler_id varchar(255) NOT NULL,
 parent_run_id uuid NOT NULL, ancestors uuid[] NOT NULL, concurrency integer NOT NULL CHECK(concurrency > 0)
);
CREATE INDEX wv_durable_budget_scope_idx ON wv_durable_budget(app_id,scheduler_id,id);
CREATE TABLE wv_durable_group (
 id uuid PRIMARY KEY, parent_run_id uuid NOT NULL, seq integer NOT NULL,
 remaining integer NOT NULL CHECK(remaining >= 0), total integer NOT NULL,
 failed integer NOT NULL DEFAULT 0, cancelled integer NOT NULL DEFAULT 0,
 result_bytes bigint NOT NULL DEFAULT 1, max_result_bytes integer NOT NULL,
 failure_mode varchar(16) NOT NULL CHECK(failure_mode IN ('collect','require-all')),
 result_mode varchar(16) NOT NULL CHECK(result_mode IN ('outcomes','summary')),
 UNIQUE(parent_run_id,seq)
);
CREATE TABLE wv_durable_member (
 group_id uuid NOT NULL REFERENCES wv_durable_group(id) ON DELETE CASCADE,
 branch_key varchar(255) NOT NULL, child_run_id uuid NOT NULL UNIQUE,
 delivered boolean NOT NULL DEFAULT false, outcome jsonb,
 PRIMARY KEY(group_id,branch_key)
);
CREATE INDEX wv_durable_member_pending_idx ON wv_durable_member(child_run_id) WHERE NOT delivered;
CREATE TABLE wv_durable_cancel_work (
 run_id uuid PRIMARY KEY, app_id varchar(40) NOT NULL, scheduler_id varchar(255) NOT NULL,
 actor jsonb, created_at timestamptz NOT NULL DEFAULT now()
);
UPDATE wv_durable_run SET due_at=created_at WHERE due_at IS NULL AND status IN ('queued','sleeping');
-- Legacy child ancestry is needed for mid-tree cancellation as well as new forks.
WITH RECURSIVE tree AS (
 SELECT id, ARRAY[]::uuid[] AS ancestors FROM wv_durable_run WHERE parent_run_id IS NULL
 UNION ALL SELECT c.id, t.ancestors || t.id FROM wv_durable_run c JOIN tree t ON c.parent_run_id=t.id
) UPDATE wv_durable_run r SET ancestor_run_ids=t.ancestors FROM tree t WHERE r.id=t.id AND r.parent_run_id IS NOT NULL;
CREATE INDEX wv_durable_run_lane_idx ON wv_durable_run(app_id,scheduler_id,leaf_group_id,due_at,id)
 WHERE status IN ('queued','sleeping','waiting');
CREATE INDEX wv_durable_run_recovery_idx ON wv_durable_run(app_id,scheduler_id,lease_expires_at,id) WHERE status='running';
CREATE INDEX wv_durable_run_ancestors_idx ON wv_durable_run USING gin(ancestor_run_ids) WHERE status NOT IN ('completed','failed','cancelled');

CREATE INDEX wv_durable_run_delivery_idx ON wv_durable_run(app_id,scheduler_id,finished_at,id)
 WHERE parent_run_id IS NOT NULL AND status IN ('completed','failed','cancelled');
