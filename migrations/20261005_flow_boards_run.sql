-- Migration: 20261005_flow_boards_run.sql
-- requires-feature: flow
--
-- The board starts its own chain. The cron lives here, not on the member streams. Run now and
-- the scheduler queue only step 1. Each later step is queued when the previous step's run
-- succeeds. A failed or cancelled step stops the chain.

ALTER TABLE wv_flow_board
    ADD COLUMN schedule_cron varchar(64),
    ADD COLUMN schedule_timezone varchar(64) NOT NULL DEFAULT 'America/New_York',
    ADD COLUMN schedule_status varchar(20) NOT NULL DEFAULT 'paused',
    ADD COLUMN next_run_at timestamptz;

ALTER TABLE wv_flow_board
    ADD CONSTRAINT wv_flow_board_ck_schedule_status
        CHECK (schedule_status IN ('active', 'paused'));

COMMENT ON COLUMN wv_flow_board.schedule_cron IS
    'Cron expression (5 or 6 fields) that queues step 1. Null means the board starts only from Run now.';

COMMENT ON COLUMN wv_flow_board.schedule_timezone IS
    'IANA time zone the cron expression is evaluated in.';

COMMENT ON COLUMN wv_flow_board.schedule_status IS
    'active lets the scheduler queue step 1; paused holds it. Existing boards default to paused.';

COMMENT ON COLUMN wv_flow_board.next_run_at IS
    'Next time the board cron will queue step 1. Null when the board has no cron. The scheduler advances it; a save rewrites it only when the schedule itself changes.';

CREATE INDEX wv_flow_board_n1 ON wv_flow_board (schedule_status, next_run_at)
    WHERE schedule_status = 'active' AND next_run_at IS NOT NULL;

CREATE TABLE wv_flow_board_run (
    id uuid PRIMARY KEY,
    board_id uuid NOT NULL,
    app_id varchar(128) NOT NULL,
    status varchar(20) NOT NULL,
    step_index integer NOT NULL,
    trigger_type varchar(20) NOT NULL,
    error text,
    started_at timestamptz NOT NULL DEFAULT now(),
    finished_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT now(),
    created_by varchar(128) NOT NULL,
    updated_at timestamptz NOT NULL DEFAULT now(),
    updated_by varchar(128) NOT NULL,
    CONSTRAINT wv_flow_board_run_ck_status CHECK (status IN ('running', 'succeeded', 'failed')),
    CONSTRAINT wv_flow_board_run_ck_trigger CHECK (trigger_type IN ('manual', 'schedule')),
    CONSTRAINT wv_flow_board_run_ck_step CHECK (step_index >= 0),
    CONSTRAINT wv_flow_board_run_fk_board
        FOREIGN KEY (board_id, app_id) REFERENCES wv_flow_board (id, app_id)
        ON DELETE CASCADE
        DEFERRABLE INITIALLY IMMEDIATE,
    -- Target for wv_flow_run.board_run_id, so a stream run cannot attach to another tenant's board run.
    CONSTRAINT wv_flow_board_run_u2 UNIQUE (id, app_id)
);

COMMENT ON TABLE wv_flow_board_run IS
    'One start of a board. step_index is the 0-based step whose stream run is in flight. The next step is queued only after that run succeeds.';

COMMENT ON COLUMN wv_flow_board_run.step_index IS
    '0-based index into wv_flow_board.steps of the step that is queued or running.';

COMMENT ON COLUMN wv_flow_board_run.error IS
    'Why a running board run stopped before the last step. Null while it is running or after it succeeds.';

CREATE UNIQUE INDEX wv_flow_board_run_u1 ON wv_flow_board_run (board_id) WHERE status = 'running';

CREATE INDEX wv_flow_board_run_n1 ON wv_flow_board_run (app_id, status);

ALTER TABLE wv_flow_run
    ADD COLUMN board_run_id uuid;

ALTER TABLE wv_flow_run
    ADD CONSTRAINT wv_flow_run_fk_board_run
        FOREIGN KEY (board_run_id, app_id) REFERENCES wv_flow_board_run (id, app_id)
        ON DELETE SET NULL (board_run_id)
        DEFERRABLE INITIALLY IMMEDIATE;

COMMENT ON COLUMN wv_flow_run.board_run_id IS
    'Set when this stream run is one step of a board run. Null when the stream was started on its own. When the run finishes, the engine uses it to queue the next step or to stop the chain.';

CREATE INDEX wv_flow_run_n7 ON wv_flow_run (board_run_id) WHERE board_run_id IS NOT NULL;
