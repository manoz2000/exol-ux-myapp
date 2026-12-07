-- Migration: publish connection-pool saturation in the scheduler heartbeat
--
-- getPoolStatus()/getReadOnlyPoolStatus() already expose waitingCount/totalCount/
-- idleCount, but nothing persisted them. A non-zero waiting count is the earliest
-- signal of the failure mode behind the 2026-08-19 outage: every pool slot pinned
-- by a reader blocked on a warehouse refresh's AccessExclusive lock, so the next
-- checkout waits out connectionTimeoutMillis and throws.
--
-- Idempotent: safe to run multiple times.

ALTER TABLE wv_scheduler_nodes ADD COLUMN IF NOT EXISTS pool_total    INTEGER;
ALTER TABLE wv_scheduler_nodes ADD COLUMN IF NOT EXISTS pool_idle     INTEGER;
ALTER TABLE wv_scheduler_nodes ADD COLUMN IF NOT EXISTS pool_waiting  INTEGER;
ALTER TABLE wv_scheduler_nodes ADD COLUMN IF NOT EXISTS ro_pool_total   INTEGER;
ALTER TABLE wv_scheduler_nodes ADD COLUMN IF NOT EXISTS ro_pool_idle    INTEGER;
ALTER TABLE wv_scheduler_nodes ADD COLUMN IF NOT EXISTS ro_pool_waiting INTEGER;
