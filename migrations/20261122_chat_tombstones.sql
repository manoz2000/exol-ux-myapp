-- Migration: 20261122_chat_tombstones.sql
--
-- Partner Hub C2b (Codex review round 15) — a deleted Command Center chat's id is never used again.
-- Chat ids are chosen by the client, and the rows keyed by a chat (messages, documents, votes,
-- suggestions, tool state, schedules) have no foreign key, so a write still in flight when its chat was
-- deleted could otherwise land in a chat someone else created later with the same id. Creating a chat
-- refuses an id recorded here. Purely additive; existing deleted chats are not back-filled (a chat id
-- that still has rows left behind is refused by the same check).

CREATE TABLE IF NOT EXISTS wv_chat_tombstones (
  chat_id     uuid PRIMARY KEY,
  deleted_at  timestamptz NOT NULL DEFAULT clock_timestamp()
);

COMMENT ON TABLE wv_chat_tombstones IS
  'Ids of deleted Command Center chats. A chat is never created again under one of these ids (Partner Hub C2b).';

-- The chat-keyed lookups the ownership checks and the cascading delete make (Codex C2b-R16-6).
CREATE INDEX IF NOT EXISTS wv_chat_document_chat_id_idx ON wv_chat_document (chat_id);
CREATE INDEX IF NOT EXISTS wv_chat_suggestion_chat_id_idx ON wv_chat_suggestion (chat_id);
CREATE INDEX IF NOT EXISTS wv_chat_tool_state_chat_id_idx ON wv_chat_tool_state (chat_id);
CREATE INDEX IF NOT EXISTS wv_chat_schedule_chat_id_idx ON wv_chat_schedule (chat_id);
