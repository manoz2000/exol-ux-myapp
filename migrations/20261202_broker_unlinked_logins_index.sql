-- Migration: 20261202_broker_unlinked_logins_index.sql
-- requires-feature: broker
--
-- The broker cleanup job (`cleanupBrokerStore`) ends sign-in records no Session ever took: rows with no
-- `session_uid` and no `ended_at` past the interaction's lifetime. This partial index holds only those rows, so
-- the job never scans the sign-in history. Additive; only the app with broker mode on has the table.

CREATE INDEX IF NOT EXISTS wv_broker_logins_unlinked
  ON wv_broker_logins (created_at)
  WHERE session_uid IS NULL AND ended_at IS NULL;
