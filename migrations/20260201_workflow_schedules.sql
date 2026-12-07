CREATE TABLE wv_workflow_schedules (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    workflow_id uuid NOT NULL UNIQUE,
    cron_expression varchar(64) NOT NULL,
    timezone varchar(64) NOT NULL DEFAULT 'America/New_York',
    status varchar(20) NOT NULL DEFAULT 'active',
    next_run_at timestamptz,
    last_run_at timestamptz,
    last_execution_id uuid,
    error_count integer NOT NULL DEFAULT 0,
    last_error text,
    app_id varchar(128) NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    created_by varchar(128) NOT NULL,
    updated_at timestamptz NOT NULL DEFAULT now(),
    updated_by varchar(128) NOT NULL,
    CONSTRAINT wv_workflow_schedules_fk1
        FOREIGN KEY (workflow_id) REFERENCES wv_workflows(id) ON DELETE CASCADE
);

CREATE INDEX wv_workflow_schedules_n1 ON wv_workflow_schedules(status, next_run_at)
    WHERE status = 'active' AND next_run_at IS NOT NULL;
