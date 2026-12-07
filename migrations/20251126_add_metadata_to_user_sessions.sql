-- Add metadata column to wv_user_sessions table
ALTER TABLE wv_user_sessions ADD COLUMN IF NOT EXISTS metadata jsonb;

-- Add metadata column to wv_user_sessions_arch table
ALTER TABLE wv_user_sessions_arch ADD COLUMN IF NOT EXISTS metadata jsonb;
