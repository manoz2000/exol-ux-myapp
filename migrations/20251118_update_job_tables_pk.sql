ALTER TABLE wv_job_schedule DROP CONSTRAINT wv_job_schedule_pkey;
ALTER TABLE wv_job_schedule ADD PRIMARY KEY (app_id, job_name);

ALTER TABLE wv_job_history DROP CONSTRAINT wv_job_history_pkey;
ALTER TABLE wv_job_history ADD PRIMARY KEY (app_id, job_run_id);
