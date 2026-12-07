CREATE TABLE wv_deployments(
    deployment_id uuid NOT NULL PRIMARY KEY,
    s3_uri text NOT NULL,
    app_version varchar(64) NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX wv_deployments_n1 ON wv_deployments(created_at);
CREATE INDEX wv_deployments_n2 ON wv_deployments(app_version);
