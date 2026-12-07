-- Add metadata JSONB column to wv_chat for storing arbitrary key-value context (e.g. projectId)
ALTER TABLE wv_chat ADD COLUMN IF NOT EXISTS metadata JSONB;

-- GIN index for efficient JSONB queries (e.g. metadata->>'projectId' = '...')
CREATE INDEX IF NOT EXISTS idx_chat_metadata ON wv_chat USING gin (metadata);
