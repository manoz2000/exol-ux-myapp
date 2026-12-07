-- Migration: 20261101_job_schedule_last_outcome.sql

-- The jobs dashboard's status, error and duration move here from wv_job_history: a scheduled
-- `errors-only` success writes no history row, and these share the row each run already updates.
ALTER TABLE wv_job_schedule
    ADD COLUMN IF NOT EXISTS last_success boolean,
    ADD COLUMN IF NOT EXISTS last_error text,
    ADD COLUMN IF NOT EXISTS last_duration_ms bigint;

-- Carry over what the dashboard shows today. Bounded by the started_at index, so it stays cheap on
-- a table that was never pruned; a job with no run this recent shows Pending until its next run.
UPDATE wv_job_schedule s
   SET last_success = h.success,
       last_error = h.error,
       last_duration_ms = h.duration_ms
  FROM (
    SELECT DISTINCT ON (app_id, job_name)
           app_id, job_name, success, error,
           (EXTRACT(EPOCH FROM (finished_at - started_at)) * 1000)::bigint AS duration_ms
      FROM wv_job_history
     WHERE started_at > now() - interval '35 days'
       AND finished_at IS NOT NULL
     ORDER BY app_id, job_name, started_at DESC
  ) h
 WHERE s.app_id = h.app_id
   AND s.job_name = h.job_name;
