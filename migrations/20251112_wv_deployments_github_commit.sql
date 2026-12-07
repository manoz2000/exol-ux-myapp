ALTER TABLE wv_deployments
    ADD COLUMN github_commit_id varchar(40),
    ADD COLUMN commit_messages text,
    ADD COLUMN label varchar(256);
