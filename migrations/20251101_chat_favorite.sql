ALTER TABLE wv_chat
  ADD COLUMN IF NOT EXISTS is_favorite boolean NOT NULL DEFAULT false;