-- Create archive table for summarized user activity (daily aggregates)
CREATE TABLE wv_user_activity_archive (
    archive_id serial PRIMARY KEY,
    app_id varchar(128) NOT NULL DEFAULT 'cop',
    activity_date date NOT NULL,
    user_name varchar(128) NOT NULL,
    event_type varchar(40) NOT NULL,
    page_url varchar(64),
    activity_count integer NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now()
);

-- Ensure we only have one row per (app, date, user, event type, page URL)
CREATE UNIQUE INDEX wv_user_activity_archive_u1
    ON wv_user_activity_archive(app_id, activity_date, user_name, event_type, page_url);

-- Helpful indexes for querying history
CREATE INDEX wv_user_activity_archive_activity_date_idx
    ON wv_user_activity_archive(activity_date);

CREATE INDEX wv_user_activity_archive_user_name_idx
    ON wv_user_activity_archive(user_name);

CREATE INDEX wv_user_activity_archive_page_url_idx
    ON wv_user_activity_archive(page_url);

CREATE INDEX wv_user_activity_archive_app_id_idx
    ON wv_user_activity_archive(app_id);

