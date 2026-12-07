CREATE TABLE wv_deployment_history(
    deployment_history_id uuid NOT NULL PRIMARY KEY,
    environment varchar(32) NOT NULL,
    s3_uri text NOT NULL,
    app_version varchar(64) NOT NULL,
    task_definition_arn text NOT NULL,
    created_at timestamptz NOT NULL,
    created_by varchar(128) NOT NULL
);

CREATE INDEX wv_deployment_history_n1 ON wv_deployment_history(created_at DESC);
CREATE INDEX wv_deployment_history_n2 ON wv_deployment_history(environment);
