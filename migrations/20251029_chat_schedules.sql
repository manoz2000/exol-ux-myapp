CREATE TABLE wv_chat_schedule
(
    id uuid NOT NULL,
    name text NOT NULL,
    instructions text NOT NULL,
    recurrence_type varchar(20) NOT NULL DEFAULT 'daily',
    recurrence_day varchar(10),
    recurrence_time time NOT NULL,
    status varchar(20) NOT NULL DEFAULT 'scheduled',
    created_by varchar(128) NOT NULL,
    updated_by varchar(128) NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    last_run_at timestamptz,
    next_run_at timestamptz,
    CONSTRAINT wv_chat_schedule_pk PRIMARY KEY (id)
);

CREATE INDEX wv_chat_schedule_n1 ON wv_chat_schedule(created_by);
CREATE INDEX wv_chat_schedule_n2 ON wv_chat_schedule(updated_at);

