-- Migration: 20261016_comment_channels.sql
--
-- Comment channels (spec docs/superpowers/specs/2026-10-14-anchored-comments-design.md §9).
-- `audience` is set on thread roots only: NULL = internal; otherwise an opaque channel key chosen by
-- the app (e.g. 'share:12'), readable by the guests the context's `access` grants it to. Replies
-- carry NULL and inherit their root's audience (enforced by the actions, not stored twice).
-- Additive: existing threads stay internal.

ALTER TABLE wv_comments ADD COLUMN audience VARCHAR(80);

ALTER TABLE wv_comments
  ADD CONSTRAINT wv_comments_audience_root_only CHECK (audience IS NULL OR is_thread);

CREATE INDEX wv_comments_thread_audience_idx
  ON wv_comments (app_id, context, context_id, audience) WHERE is_thread;
