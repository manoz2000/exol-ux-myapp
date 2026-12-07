-- Migration: 20261015_comment_threads.sql
--
-- Anchored, resolvable comment threads on the existing comment table
-- (spec docs/superpowers/specs/2026-10-14-anchored-comments-design.md §3).
-- Additive only: every new column is nullable or defaulted, so flat-stream rows and the
-- `Comments` component are unchanged. A thread root has is_thread = TRUE and thread_id NULL;
-- a reply has thread_id = the root's id; a flat-stream row has neither.

ALTER TABLE wv_comments
  ADD COLUMN thread_id   VARCHAR(40),
  ADD COLUMN anchor      JSONB,
  ADD COLUMN anchor_kind VARCHAR(40),
  ADD COLUMN resolved_at TIMESTAMPTZ,
  ADD COLUMN resolved_by VARCHAR(128),
  ADD COLUMN edited_at   TIMESTAMPTZ,
  ADD COLUMN deleted_at  TIMESTAMPTZ,
  ADD COLUMN mentions    TEXT[] NOT NULL DEFAULT '{}',
  ADD COLUMN metadata    JSONB NOT NULL DEFAULT '{}',
  ADD COLUMN is_thread   BOOLEAN NOT NULL DEFAULT FALSE;

ALTER TABLE wv_comments
  ADD CONSTRAINT wv_comments_thread_shape CHECK (
    (is_thread AND thread_id IS NULL) OR (NOT is_thread)
  ),
  ADD CONSTRAINT wv_comments_root_only CHECK (
    is_thread OR (anchor IS NULL AND anchor_kind IS NULL AND resolved_at IS NULL AND resolved_by IS NULL)
  ),
  ADD CONSTRAINT wv_comments_anchor_kind CHECK (
    (anchor IS NULL AND anchor_kind IS NULL) OR (anchor IS NOT NULL AND anchor_kind = anchor ->> 'kind')
  ),
  ADD CONSTRAINT wv_comments_anchor_size CHECK (anchor IS NULL OR octet_length(anchor::text) <= 8192),
  ADD CONSTRAINT wv_comments_metadata_size CHECK (octet_length(metadata::text) <= 16384);

CREATE INDEX wv_comments_threads_idx
  ON wv_comments (app_id, context, context_id, resolved_at) WHERE is_thread;
CREATE INDEX wv_comments_thread_replies_idx ON wv_comments (thread_id, id) WHERE thread_id IS NOT NULL;
CREATE INDEX wv_comments_mentions_idx ON wv_comments USING gin (mentions);
