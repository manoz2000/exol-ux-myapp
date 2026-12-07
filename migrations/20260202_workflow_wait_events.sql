-- Workflow Wait Events
-- Stores wait event requests created by the Wait for Event workflow step

CREATE TABLE wv_workflow_wait_events (
    id uuid PRIMARY KEY,
    execution_id uuid NOT NULL,
    node_id varchar(40) NOT NULL,
    branch_key varchar(128),

    -- Event matching
    event_namespace varchar(128) NOT NULL,  -- Required namespace for scoping
    event_key varchar(256) NOT NULL,        -- Key for matching signals within namespace

    -- Context
    title varchar(256) NOT NULL,
    description text,
    context_data jsonb,

    -- State
    status varchar(20) NOT NULL, -- 'waiting', 'received', 'expired', 'cancelled'

    -- Event data (populated when signal received)
    event_payload jsonb,                    -- Payload from the external signal
    received_at timestamptz,                -- When the signal was received
    received_from varchar(256),             -- Source identifier (API key name, system name)

    -- Timing
    expires_at timestamptz,
    created_at timestamptz NOT NULL,
    updated_at timestamptz NOT NULL,
    completed_at timestamptz,

    created_by varchar(128) NOT NULL,
    updated_by varchar(128) NOT NULL
);

-- Index for finding wait event by execution and node (used on workflow resume)
CREATE INDEX wv_workflow_wait_events_n1 ON wv_workflow_wait_events(execution_id, node_id);

-- Unique index for event matching - only one waiting event per namespace+key combination
CREATE UNIQUE INDEX wv_workflow_wait_events_u1 ON wv_workflow_wait_events(event_namespace, event_key)
    WHERE status = 'waiting';

-- Index for expiration processing
CREATE INDEX wv_workflow_wait_events_n2 ON wv_workflow_wait_events(status, expires_at)
    WHERE status = 'waiting';
