CREATE TABLE wv_tiny_urls (
    short_id varchar(40) PRIMARY KEY,
    original_url text NOT NULL,
    user_name varchar(128) NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    expires_at timestamptz,
    click_count integer NOT NULL DEFAULT 0
);

CREATE INDEX wv_tiny_urls_n1 ON wv_tiny_urls(user_name);
CREATE INDEX wv_tiny_urls_n2 ON wv_tiny_urls(created_at);
CREATE INDEX wv_tiny_urls_n3 ON wv_tiny_urls(expires_at);