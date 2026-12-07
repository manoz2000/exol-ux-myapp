-- Migration: Add scheduler_id column to job tables for local dev isolation
--
-- In production, scheduler_id = 'production' and all Fargate instances process these jobs.
-- In local dev, scheduler_id = hostname, so each dev's scheduler only processes their own jobs.
-- This allows multiple devs to share a database while isolating job processing.
--
-- Idempotent: safe to run multiple times.

ALTER TABLE wv_email_requests ADD COLUMN IF NOT EXISTS scheduler_id varchar(128) NOT NULL DEFAULT 'production';
ALTER TABLE wv_workflow_executions ADD COLUMN IF NOT EXISTS scheduler_id varchar(128) NOT NULL DEFAULT 'production';
ALTER TABLE wv_workflow_schedules ADD COLUMN IF NOT EXISTS scheduler_id varchar(128) NOT NULL DEFAULT 'production';
ALTER TABLE wv_job_schedule ADD COLUMN IF NOT EXISTS scheduler_id varchar(128) NOT NULL DEFAULT 'production';
ALTER TABLE wv_chat_schedule ADD COLUMN IF NOT EXISTS scheduler_id varchar(128) NOT NULL DEFAULT 'production';

-- Update wv_job_schedule primary key to include scheduler_id (idempotent: drop + add)
-- Each scheduler instance needs its own job schedule entries
ALTER TABLE wv_job_schedule DROP CONSTRAINT IF EXISTS wv_job_schedule_pkey;
ALTER TABLE wv_job_schedule ADD PRIMARY KEY (app_id, scheduler_id, job_name);

-- Create indexes for efficient filtering
CREATE INDEX IF NOT EXISTS wv_email_requests_scheduler_id_idx ON wv_email_requests(scheduler_id);
CREATE INDEX IF NOT EXISTS wv_workflow_executions_scheduler_id_idx ON wv_workflow_executions(scheduler_id);
CREATE INDEX IF NOT EXISTS wv_workflow_schedules_scheduler_id_idx ON wv_workflow_schedules(scheduler_id);
CREATE INDEX IF NOT EXISTS wv_chat_schedule_scheduler_id_idx ON wv_chat_schedule(scheduler_id);
