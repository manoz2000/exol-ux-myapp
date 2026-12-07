CREATE TABLE wv_chat
(
    agent varchar(40) NOT NULL,
    id uuid NOT NULL,
    created_at timestamptz NOT NULL,
    created_by varchar(128) NOT NULL,
    title text NOT NULL,
    visibility varchar(10) NOT NULL DEFAULT 'private',
    last_context jsonb,
    CONSTRAINT wv_chat_pk PRIMARY KEY (id)
);

CREATE INDEX wv_chat_n1 ON wv_chat(created_by);

CREATE TABLE wv_chat_message
(
    id uuid NOT NULL,
    chat_id uuid NOT NULL,
    role varchar(30) NOT NULL,
    parts jsonb NOT NULL,
    attachments jsonb NOT NULL,
    created_at timestamptz NOT NULL,
    CONSTRAINT wv_chat_message_pk PRIMARY KEY (id)
);

CREATE INDEX wv_chat_message_n1 ON wv_chat_message(chat_id);

CREATE TABLE wv_chat_document
(
    id uuid NOT NULL,
    chat_id uuid NOT NULL,
    created_at timestamptz NOT NULL,
    title text NOT NULL,
    content text,
    user_name varchar(128) NOT NULL,
    kind varchar(30) NOT NULL DEFAULT 'text',
    CONSTRAINT wv_chat_document_pk PRIMARY KEY (id, created_at)
);

CREATE TABLE wv_chat_suggestion
(
    id uuid NOT NULL,
    chat_id uuid NOT NULL,
    document_id uuid NOT NULL,
    document_created_at timestamptz NOT NULL,
    original_text text NOT NULL,
    suggested_text text NOT NULL,
    description text,
    is_resolved boolean NOT NULL DEFAULT false,
    user_name varchar(128) NOT NULL,
    created_at timestamptz NOT NULL,
    CONSTRAINT wv_chat_suggestion_pk PRIMARY KEY (id)
);

CREATE INDEX wv_chat_suggestion_n1 ON wv_chat_suggestion(document_id);

CREATE TABLE wv_chat_vote
(
    chat_id uuid NOT NULL,
    message_id uuid NOT NULL,
    is_upvoted boolean NOT NULL,
    CONSTRAINT wv_chat_vote_pk PRIMARY KEY (chat_id, message_id)
);

CREATE TABLE wv_chat_tool_state
(
    chat_id uuid NOT NULL,
    tool_call_id varchar(60) NOT NULL,
    state jsonb NOT NULL,
    updated_at timestamptz NOT NULL,
    updated_by varchar(128) NOT NULL,
    CONSTRAINT wv_chat_tool_state_pk PRIMARY KEY (tool_call_id, chat_id)
);
