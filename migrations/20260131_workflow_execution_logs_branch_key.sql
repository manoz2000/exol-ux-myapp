-- Add branch_key to workflow execution logs so the same node in different Fork branches
-- gets separate log rows (reuse/success is per branch, not per execution+node only).
ALTER TABLE wv_workflow_execution_logs
  ADD COLUMN IF NOT EXISTS branch_key text;

CREATE INDEX IF NOT EXISTS wv_workflow_execution_logs_n3
  ON wv_workflow_execution_logs(execution_id, node_id, branch_key);
