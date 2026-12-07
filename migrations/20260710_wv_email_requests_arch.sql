-- Migration: 20260710_wv_email_requests_arch.sql
-- Archive table for terminal email requests older than 7 days

CREATE TABLE wv_email_requests_arch (
    request_id integer PRIMARY KEY,
    to_address varchar(255),
    subject varchar(255),
    mail_options jsonb NOT NULL,
    attempt_count integer NOT NULL DEFAULT 0,
    last_error text,
    next_attempt_at timestamptz NOT NULL,
    sent_at timestamptz,
    created_at timestamptz NOT NULL,
    app_id varchar(128) NOT NULL DEFAULT 'core',
    scheduler_id varchar(128) NOT NULL DEFAULT 'production'
);

CREATE INDEX wv_email_requests_arch_sent_at_idx ON wv_email_requests_arch(sent_at);
CREATE INDEX wv_email_requests_arch_created_at_idx ON wv_email_requests_arch(created_at);
CREATE INDEX wv_email_requests_arch_app_id_idx ON wv_email_requests_arch(app_id);
