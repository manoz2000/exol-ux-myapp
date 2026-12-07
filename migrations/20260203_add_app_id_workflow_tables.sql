-- Add app_id to workflow tables for multi-app (per-server) isolation.
-- Each app runs on its own Node.js server; jobs filter by app_id.

ALTER TABLE wv_workflow_executions ADD COLUMN app_id varchar(128) NOT NULL DEFAULT 'cop';
ALTER TABLE wv_workflow_execution_logs ADD COLUMN app_id varchar(128) NOT NULL DEFAULT 'cop';
ALTER TABLE wv_workflow_integrations ADD COLUMN app_id varchar(128) NOT NULL DEFAULT 'cop';
ALTER TABLE wv_workflow_api_keys ADD COLUMN app_id varchar(128) NOT NULL DEFAULT 'cop';
ALTER TABLE wv_workflow_wait_events ADD COLUMN app_id varchar(128) NOT NULL DEFAULT 'cop';
ALTER TABLE wv_workflow_approval_requests ADD COLUMN app_id varchar(128) NOT NULL DEFAULT 'cop';
ALTER TABLE wv_workflow_approval_decisions ADD COLUMN app_id varchar(128) NOT NULL DEFAULT 'cop';

CREATE INDEX IF NOT EXISTS wv_workflow_executions_app_id_idx ON wv_workflow_executions(app_id);
CREATE INDEX IF NOT EXISTS wv_workflow_execution_logs_app_id_idx ON wv_workflow_execution_logs(app_id);
CREATE INDEX IF NOT EXISTS wv_workflow_integrations_app_id_idx ON wv_workflow_integrations(app_id);
CREATE INDEX IF NOT EXISTS wv_workflow_api_keys_app_id_idx ON wv_workflow_api_keys(app_id);
CREATE INDEX IF NOT EXISTS wv_workflow_wait_events_app_id_idx ON wv_workflow_wait_events(app_id);
CREATE INDEX IF NOT EXISTS wv_workflow_approval_requests_app_id_idx ON wv_workflow_approval_requests(app_id);
CREATE INDEX IF NOT EXISTS wv_workflow_approval_decisions_app_id_idx ON wv_workflow_approval_decisions(app_id);

-- Backfill from parent tables
UPDATE wv_workflow_executions e SET app_id = w.app_id FROM wv_workflows w WHERE e.workflow_id = w.id;

UPDATE wv_workflow_execution_logs l SET app_id = e.app_id FROM wv_workflow_executions e WHERE l.execution_id = e.id;
UPDATE wv_workflow_wait_events we SET app_id = e.app_id FROM wv_workflow_executions e WHERE we.execution_id = e.id;
UPDATE wv_workflow_approval_requests ar SET app_id = e.app_id FROM wv_workflow_executions e WHERE ar.execution_id = e.id;

UPDATE wv_workflow_approval_decisions d SET app_id = ar.app_id FROM wv_workflow_approval_requests ar WHERE d.approval_request_id = ar.id;
