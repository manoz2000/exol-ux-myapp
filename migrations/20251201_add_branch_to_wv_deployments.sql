ALTER TABLE wv_deployments
    ADD COLUMN branch varchar(128) NOT NULL DEFAULT 'main';

ALTER TABLE wv_deployment_history
    ADD COLUMN branch varchar(128) NOT NULL DEFAULT 'main';
