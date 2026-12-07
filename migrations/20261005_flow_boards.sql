-- Migration: 20261005_flow_boards.sql
-- requires-feature: flow
--
-- A board is an ordered list of existing streams, named by an operator. Flow still runs each
-- stream on its own. The board is only the grouping the Boards page reads to say whether that
-- sequence has moved through.

CREATE TABLE wv_flow_board (
    id uuid PRIMARY KEY,
    app_id varchar(128) NOT NULL,
    name varchar(128) NOT NULL,
    steps jsonb NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    created_by varchar(128) NOT NULL,
    updated_at timestamptz NOT NULL DEFAULT now(),
    updated_by varchar(128) NOT NULL,
    CONSTRAINT wv_flow_board_ck_name CHECK (length(btrim(name)) > 0),
    CONSTRAINT wv_flow_board_ck_steps CHECK (jsonb_typeof(steps) = 'array' AND jsonb_array_length(steps) >= 1),
    -- Target for wv_flow_board_run, so a board run cannot point at another tenant's board.
    CONSTRAINT wv_flow_board_u2 UNIQUE (id, app_id)
);

COMMENT ON TABLE wv_flow_board IS
    'A named, ordered chain of Flow streams. Each step is {"streamId": "<uuid>"}. The order is the operator''s: a custom SQL stream may be step 1 and a RaaS stream step 2.';

COMMENT ON COLUMN wv_flow_board.steps IS
    'JSON array of {"streamId"} in chain order. The same stream may not appear twice. Streams are not deleted when a board is.';

CREATE UNIQUE INDEX wv_flow_board_u1 ON wv_flow_board (app_id, name);
