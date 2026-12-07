CREATE TABLE IF NOT EXISTS wv_comments (
    id VARCHAR(40) PRIMARY KEY,
    comment TEXT NOT NULL,
    author VARCHAR(128) NOT NULL,
    context_id VARCHAR(128) NOT NULL,
    context VARCHAR(40) NOT NULL,
    parent_id VARCHAR(40),
    attachments JSONB DEFAULT '[]'::jsonb,
    reactions JSONB DEFAULT '{}'::jsonb,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL,
    updated_at TIMESTAMP WITH TIME ZONE
);

CREATE INDEX IF NOT EXISTS wv_comments_n1 ON wv_comments(context_id, context);

CREATE TABLE IF NOT EXISTS wv_comment_views (
    viewer VARCHAR(128) NOT NULL,
    context_id VARCHAR(128) NOT NULL,
    context VARCHAR(40) NOT NULL,
    viewed_at TIMESTAMP WITH TIME ZONE NOT NULL,
    PRIMARY KEY (context_id, context, viewer)
);
