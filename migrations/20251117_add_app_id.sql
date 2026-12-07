-- Migration: Add app_id column to all tables for multi-application support
-- This allows multiple applications sharing the same database schema to have their data isolated

ALTER TABLE wv_job_schedule ADD COLUMN app_id varchar(128) NOT NULL DEFAULT 'core';
ALTER TABLE wv_job_history ADD COLUMN app_id varchar(128) NOT NULL DEFAULT 'core';
ALTER TABLE wv_roles ADD COLUMN app_id varchar(128) NOT NULL DEFAULT 'core';
ALTER TABLE wv_user_roles ADD COLUMN app_id varchar(128) NOT NULL DEFAULT 'core';
ALTER TABLE wv_audit ADD COLUMN app_id varchar(128) NOT NULL DEFAULT 'core';
ALTER TABLE wv_saved_search ADD COLUMN app_id varchar(128) NOT NULL DEFAULT 'core';
ALTER TABLE wv_user_activity ADD COLUMN app_id varchar(128) NOT NULL DEFAULT 'core';
ALTER TABLE wv_logs ADD COLUMN app_id varchar(128) NOT NULL DEFAULT 'core';
ALTER TABLE wv_email_requests ADD COLUMN app_id varchar(128) NOT NULL DEFAULT 'core';
ALTER TABLE wv_comments ADD COLUMN app_id varchar(128) NOT NULL DEFAULT 'core';
ALTER TABLE wv_ttl_store ADD COLUMN app_id varchar(128) NOT NULL DEFAULT 'core';
ALTER TABLE wv_sql_history ADD COLUMN app_id varchar(128) NOT NULL DEFAULT 'core';
ALTER TABLE wv_tiny_urls ADD COLUMN app_id varchar(128) NOT NULL DEFAULT 'core';
ALTER TABLE wv_chat ADD COLUMN app_id varchar(128) NOT NULL DEFAULT 'core';
ALTER TABLE wv_chat_schedule ADD COLUMN app_id varchar(128) NOT NULL DEFAULT 'core';
ALTER TABLE wv_deployments ADD COLUMN app_id varchar(128) NOT NULL DEFAULT 'core';
ALTER TABLE wv_deployment_history ADD COLUMN app_id varchar(128) NOT NULL DEFAULT 'core';
ALTER TABLE wv_comment_views ADD COLUMN app_id varchar(128) NOT NULL DEFAULT 'core';

-- Create indexes on app_id for better query performance
-- Using _app_id_idx suffix to avoid conflicts with existing indexes
CREATE INDEX IF NOT EXISTS wv_job_schedule_app_id_idx ON wv_job_schedule(app_id);
CREATE INDEX IF NOT EXISTS wv_job_history_app_id_idx ON wv_job_history(app_id);
CREATE INDEX IF NOT EXISTS wv_roles_app_id_idx ON wv_roles(app_id);
CREATE INDEX IF NOT EXISTS wv_user_roles_app_id_idx ON wv_user_roles(app_id);
CREATE INDEX IF NOT EXISTS wv_audit_app_id_idx ON wv_audit(app_id);
CREATE INDEX IF NOT EXISTS wv_saved_search_app_id_idx ON wv_saved_search(app_id);
CREATE INDEX IF NOT EXISTS wv_user_activity_app_id_idx ON wv_user_activity(app_id);
CREATE INDEX IF NOT EXISTS wv_logs_app_id_idx ON wv_logs(app_id);
CREATE INDEX IF NOT EXISTS wv_email_requests_app_id_idx ON wv_email_requests(app_id);
CREATE INDEX IF NOT EXISTS wv_comments_app_id_idx ON wv_comments(app_id);
CREATE INDEX IF NOT EXISTS wv_ttl_store_app_id_idx ON wv_ttl_store(app_id);
CREATE INDEX IF NOT EXISTS wv_sql_history_app_id_idx ON wv_sql_history(app_id);
CREATE INDEX IF NOT EXISTS wv_tiny_urls_app_id_idx ON wv_tiny_urls(app_id);
CREATE INDEX IF NOT EXISTS wv_chat_app_id_idx ON wv_chat(app_id);
CREATE INDEX IF NOT EXISTS wv_chat_schedule_app_id_idx ON wv_chat_schedule(app_id);
CREATE INDEX IF NOT EXISTS wv_deployments_app_id_idx ON wv_deployments(app_id);
CREATE INDEX IF NOT EXISTS wv_deployment_history_app_id_idx ON wv_deployment_history(app_id);
CREATE INDEX IF NOT EXISTS wv_comment_views_app_id_idx ON wv_comment_views(app_id);
