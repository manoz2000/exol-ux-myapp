-- Workflow Approval Requests
-- Stores approval requests created by the Approval workflow step

CREATE TABLE wv_workflow_approval_requests (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    execution_id uuid NOT NULL,
    node_id varchar(40) NOT NULL,
    branch_key varchar(128),

    -- Configuration
    approval_type varchar(20) NOT NULL DEFAULT 'single', -- 'single', 'any', 'all'
    required_approvals integer NOT NULL DEFAULT 1,
    approver_users jsonb,      -- ["user1", "user2"]
    approver_roles jsonb,      -- ["admin", "manager"]

    -- Context
    title varchar(256) NOT NULL,
    description text,
    context_data jsonb,

    -- State
    status varchar(20) NOT NULL DEFAULT 'pending', -- 'pending', 'approved', 'rejected', 'expired'
    current_approvals integer NOT NULL DEFAULT 0,

    -- Timing
    expires_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT now(),
    completed_at timestamptz,

    created_by varchar(128) NOT NULL,
    updated_by varchar(128) NOT NULL
);

-- Index for finding approval by execution and node (used on workflow resume)
CREATE INDEX wv_workflow_approval_requests_n1 ON wv_workflow_approval_requests(execution_id, node_id);

-- Index for finding pending approvals (used by pending approvals API)
CREATE INDEX wv_workflow_approval_requests_n2 ON wv_workflow_approval_requests(status, expires_at)
    WHERE status = 'pending';

-- Index for finding approvals by user (GIN index on jsonb array)
CREATE INDEX wv_workflow_approval_requests_n3 ON wv_workflow_approval_requests
    USING gin(approver_users jsonb_path_ops) WHERE status = 'pending';

-- Index for finding approvals by role (GIN index on jsonb array)
CREATE INDEX wv_workflow_approval_requests_n4 ON wv_workflow_approval_requests
    USING gin(approver_roles jsonb_path_ops) WHERE status = 'pending';

-- Foreign key to workflow executions
ALTER TABLE wv_workflow_approval_requests ADD CONSTRAINT wv_workflow_approval_requests_fk1
    FOREIGN KEY (execution_id) REFERENCES wv_workflow_executions(id) ON DELETE CASCADE;


-- Workflow Approval Decisions
-- Stores individual decisions made by approvers

CREATE TABLE wv_workflow_approval_decisions (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    approval_request_id uuid NOT NULL,
    decision varchar(20) NOT NULL,  -- 'approved', 'rejected'
    comment text,
    decided_at timestamptz NOT NULL DEFAULT now(),
    created_at timestamptz NOT NULL DEFAULT now(),
    created_by varchar(128) NOT NULL
);

-- Index for finding decisions by approval request
CREATE INDEX wv_workflow_approval_decisions_n1 ON wv_workflow_approval_decisions(approval_request_id);

-- Foreign key to approval requests
ALTER TABLE wv_workflow_approval_decisions ADD CONSTRAINT wv_workflow_approval_decisions_fk1
    FOREIGN KEY (approval_request_id) REFERENCES wv_workflow_approval_requests(id) ON DELETE CASCADE;
