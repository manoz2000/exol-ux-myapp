-- requires-feature: messaging
-- App-to-app messaging: a transactional outbox, the consumer's deduplicating inbox and the durable
-- cutoff that keeps every accepted event's UUID in that inbox. See .claude/rules/messaging.md.

CREATE TABLE wv_event_outbox (
  seq bigserial PRIMARY KEY,
  event_id uuid NOT NULL UNIQUE,
  app_id varchar(128) NOT NULL,
  scheduler_id varchar(128) NOT NULL,
  topic text NOT NULL,
  event_type text NOT NULL,
  ordering_key text,
  payload jsonb NOT NULL,
  attributes jsonb NOT NULL DEFAULT '{}',
  occurred_at timestamptz NOT NULL DEFAULT now(),
  attempt_count integer NOT NULL DEFAULT 0,
  next_attempt_at timestamptz NOT NULL DEFAULT now(),
  claim_token uuid,
  lease_until timestamptz,
  last_error text,
  published_at timestamptz,
  provider_message_id text,
  dead_at timestamptz,
  skipped_at timestamptz,
  CONSTRAINT wv_event_outbox_ordering_key_not_empty CHECK (ordering_key <> '')
);

CREATE INDEX wv_event_outbox_due_idx ON wv_event_outbox (app_id, scheduler_id, next_attempt_at)
  WHERE published_at IS NULL AND skipped_at IS NULL AND dead_at IS NULL;

CREATE INDEX wv_event_outbox_key_idx ON wv_event_outbox (app_id, scheduler_id, topic, ordering_key, seq)
  WHERE ordering_key IS NOT NULL AND published_at IS NULL AND skipped_at IS NULL;

CREATE INDEX wv_event_outbox_published_idx ON wv_event_outbox (app_id, published_at) WHERE published_at IS NOT NULL;

CREATE TABLE wv_event_inbox (
  app_id varchar(128) NOT NULL,
  subscription text NOT NULL,
  event_id uuid NOT NULL,
  event_type text NOT NULL,
  source_app_id varchar(128) NOT NULL,
  occurred_at timestamptz NOT NULL,
  processed_at timestamptz NOT NULL DEFAULT now(),
  outcome text NOT NULL DEFAULT 'processed' CHECK (outcome IN ('processed', 'rejected')),
  PRIMARY KEY (app_id, subscription, event_id)
);

CREATE INDEX wv_event_inbox_occurred_idx ON wv_event_inbox (app_id, subscription, occurred_at);

CREATE TABLE wv_event_inbox_cutoff (
  app_id varchar(128) NOT NULL,
  subscription text NOT NULL,
  cutoff timestamptz NOT NULL,
  PRIMARY KEY (app_id, subscription)
);
