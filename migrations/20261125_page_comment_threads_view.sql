-- Migration: 20261125_page_comment_threads_view.sql
--
-- Page comments (spec docs/superpowers/specs/2026-11-24-page-comments-design.md §8.3): one row per
-- page comment thread (a `wv_comments` thread root under context 'core.pageComments') that is not
-- wholly deleted, for the read-only `PageCommentThreads` DataSource behind the Page Comments admin
-- page. No new table: the view reads the existing comment threads. Every column matches
-- `PageCommentThreadRow` (snake_case). Queries filter by `app_id` (the DataSource's APP_ID attribute).
--
-- status: 'resolved' when the thread is resolved, else `metadata.review.status`, else 'open'.
-- status_by / status_at: who resolved it and when, else who set the review status and when.
-- body: the root comment's text ('' once the root is deleted; the thread stays while a reply lives).
-- last_activity_at: the latest of the root, any reply and the resolve, as the threads list orders.
-- last_author: the author of the latest live comment (root or reply).
-- reply_count: the live (not deleted) replies.

CREATE OR REPLACE VIEW wv_page_comment_threads_v AS
SELECT c.id,
       c.app_id,
       c.context_id AS page_key,
       NULLIF(c.metadata ->> 'title', '') AS page_title,
       c.anchor ->> 'path' AS page_path,
       c.anchor ->> 'label' AS anchor_label,
       NULLIF(c.metadata ->> 'kind', '') AS kind,
       CASE
         WHEN c.resolved_at IS NOT NULL THEN 'resolved'
         ELSE COALESCE(c.metadata -> 'review' ->> 'status', 'open')
       END::varchar(20) AS status,
       CASE
         WHEN c.resolved_at IS NOT NULL THEN c.resolved_by
         ELSE c.metadata -> 'review' ->> 'by'
       END AS status_by,
       CASE
         WHEN c.resolved_at IS NOT NULL THEN c.resolved_at
         ELSE (c.metadata -> 'review' ->> 'at')::timestamptz
       END AS status_at,
       c.author,
       CASE WHEN c.author LIKE 'guest:%' THEN c.author ELSE COALESCE(ua.display_name, c.author) END AS author_name,
       CASE WHEN c.deleted_at IS NULL THEN c.comment ELSE '' END AS body,
       c.created_at,
       GREATEST(c.created_at, COALESCE(r.last_at, c.created_at), COALESCE(c.resolved_at, c.created_at)) AS last_activity_at,
       COALESCE(lr.author, c.author) AS last_author,
       COALESCE(r.live, 0) AS reply_count,
       c.resolved_at,
       c.resolved_by
  FROM wv_comments c
  LEFT JOIN wv_users ua ON ua.user_name = c.author AND c.author NOT LIKE 'guest:%'
  LEFT JOIN LATERAL (
    SELECT (COUNT(*) FILTER (WHERE x.deleted_at IS NULL))::int AS live, MAX(x.created_at) AS last_at
      FROM wv_comments x
     WHERE x.thread_id = c.id AND x.app_id = c.app_id
  ) r ON TRUE
  -- The latest live comment's author: the latest live reply, else the root while it is live.
  LEFT JOIN LATERAL (
    SELECT y.author
      FROM wv_comments y
     WHERE y.thread_id = c.id AND y.app_id = c.app_id AND y.deleted_at IS NULL
     ORDER BY y.created_at DESC, y.id DESC
     LIMIT 1
  ) lr ON TRUE
 WHERE c.is_thread
   AND c.context = 'core.pageComments'
   AND (c.deleted_at IS NULL OR COALESCE(r.live, 0) > 0);
