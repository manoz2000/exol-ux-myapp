ALTER TABLE wv_chat_schedule
  ADD COLUMN IF NOT EXISTS agent varchar(32) NOT NULL DEFAULT 'text2sql';

CREATE INDEX IF NOT EXISTS wv_chat_schedule_n3 ON wv_chat_schedule(agent);

ALTER TABLE wv_chat_schedule
  ADD COLUMN IF NOT EXISTS chat_id uuid NOT NULL DEFAULT gen_random_uuid();
