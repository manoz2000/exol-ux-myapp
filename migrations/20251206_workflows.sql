CREATE TABLE wv_workflows (
    id uuid PRIMARY KEY,
    name text NOT NULL,
    description text,
    user_name varchar(128) NOT NULL,
    nodes jsonb NOT NULL,
    edges jsonb NOT NULL,
    visibility varchar(10) NOT NULL DEFAULT 'private',
    app_id varchar(128) NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    created_by varchar(128) NOT NULL,
    updated_at timestamptz NOT NULL DEFAULT now(),
    updated_by varchar(128) NOT NULL
);

CREATE INDEX wv_workflows_n1 ON wv_workflows(user_name);
CREATE INDEX wv_workflows_n2 ON wv_workflows(app_id);
CREATE INDEX wv_workflows_n3 ON wv_workflows(created_at);

CREATE TABLE wv_workflow_executions (
    id uuid PRIMARY KEY,
    workflow_id uuid NOT NULL,
    user_name varchar(128) NOT NULL,
    status varchar(20) NOT NULL,
    error text,
    started_at timestamptz NOT NULL DEFAULT now(),
    completed_at timestamptz,
    duration integer,
    retry_count integer NOT NULL DEFAULT 0,
    max_retries integer NOT NULL DEFAULT 3,
    next_retry_at timestamptz,
    last_error text,
    checkpoint_data jsonb NOT NULL DEFAULT jsonb_build_object(
        'input', NULL::jsonb,
        'outputs', '{}'::jsonb,
        'results', '{}'::jsonb,
        'completedNodes', '[]'::jsonb
    ),
    created_at timestamptz NOT NULL DEFAULT now(),
    created_by varchar(128) NOT NULL,
    updated_at timestamptz NOT NULL DEFAULT now(),
    updated_by varchar(128) NOT NULL
);

CREATE INDEX wv_workflow_executions_n1 ON wv_workflow_executions(workflow_id);
CREATE INDEX wv_workflow_executions_n2 ON wv_workflow_executions(started_at);
CREATE INDEX wv_workflow_executions_n3 ON wv_workflow_executions(status);
CREATE INDEX wv_workflow_executions_n4 
  ON wv_workflow_executions(status, next_retry_at) 
  WHERE status = 'running' AND next_retry_at IS NOT NULL;

ALTER TABLE wv_workflow_executions ADD CONSTRAINT wv_workflow_executions_fk1 
    FOREIGN KEY (workflow_id) REFERENCES wv_workflows(id) ON DELETE CASCADE;

CREATE TABLE wv_workflow_execution_logs (
    id uuid PRIMARY KEY,
    execution_id uuid NOT NULL,
    node_id uuid NOT NULL,
    node_name varchar(128) NOT NULL,
    node_type varchar(128) NOT NULL,
    status varchar(20) NOT NULL,
    input jsonb,
    output jsonb,
    error text,
    started_at timestamptz NOT NULL DEFAULT now(),
    completed_at timestamptz,
    duration integer,
    timestamp timestamptz NOT NULL DEFAULT now(),
    retry_count integer NOT NULL DEFAULT 0,
    next_retry_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT now(),
    created_by varchar(128) NOT NULL,
    updated_at timestamptz NOT NULL DEFAULT now(),
    updated_by varchar(128) NOT NULL
);

CREATE INDEX wv_workflow_execution_logs_n1 ON wv_workflow_execution_logs(execution_id);
CREATE INDEX wv_workflow_execution_logs_n2 ON wv_workflow_execution_logs(timestamp);

ALTER TABLE wv_workflow_execution_logs ADD CONSTRAINT wv_workflow_execution_logs_fk1 
    FOREIGN KEY (execution_id) REFERENCES wv_workflow_executions(id) ON DELETE CASCADE;

CREATE TABLE wv_workflow_integrations (
    id uuid PRIMARY KEY,
    user_name varchar(128) NOT NULL,
    name varchar(128) NOT NULL,
    type varchar(40) NOT NULL,
    config text NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    created_by varchar(128) NOT NULL,
    updated_at timestamptz NOT NULL DEFAULT now(),
    updated_by varchar(128) NOT NULL
);

CREATE INDEX wv_workflow_integrations_n1 ON wv_workflow_integrations(user_name);

CREATE TABLE wv_workflow_api_keys (
    id uuid PRIMARY KEY,
    user_name varchar(128) NOT NULL,
    name varchar(128),
    key_hash text NOT NULL,
    key_prefix text NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    created_by varchar(128) NOT NULL,
    updated_at timestamptz NOT NULL DEFAULT now(),
    updated_by varchar(128) NOT NULL,
    last_used_at timestamptz
);

CREATE UNIQUE INDEX wv_workflow_api_keys_u1 ON wv_workflow_api_keys(key_hash);
