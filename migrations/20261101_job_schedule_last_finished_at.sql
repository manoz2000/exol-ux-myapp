-- Migration: 20261101_job_schedule_last_finished_at.sql

-- When any run last finished, scheduled or manual, for the jobs dashboard. last_run stays
-- scheduled-only: the stale-job monitor reads it to tell that the scheduler is still running a job.
ALTER TABLE wv_job_schedule ADD COLUMN IF NOT EXISTS last_finished_at timestamptz;
