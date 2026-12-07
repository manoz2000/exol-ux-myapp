-- Migration: 20261125_page_comment_threads_view_activity.sql
--
-- Page comments (spec docs/superpowers/specs/2026-11-24-page-comments-design.md §7.6, §8.3): the
-- admin page's "New since my last visit" pairs `last_activity_at` with `last_author`. The first
-- version took the timestamp from every reply (deleted ones included) and the resolve, but the author
-- from live comments only, so deleting your own reply could mark someone else's thread new. Both now
-- come from ONE event: the latest of the live comments (root while live, live replies), the latest
-- review status change (`metadata.review.at` / `.by`) and the resolve (`resolved_at` / `resolved_by`).
-- Same columns, same order, so `CREATE OR REPLACE VIEW` keeps the DataSource unchanged.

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
       COALESCE(la.at, c.created_at) AS last_activity_at,
       COALESCE(la.actor, c.author)::varchar(128) AS last_author,
       COALESCE(r.live, 0) AS reply_count,
       c.resolved_at,
       c.resolved_by
  FROM wv_comments c
  LEFT JOIN wv_users ua ON ua.user_name = c.author AND c.author NOT LIKE 'guest:%'
  LEFT JOIN LATERAL (
    SELECT (COUNT(*) FILTER (WHERE x.deleted_at IS NULL))::int AS live
      FROM wv_comments x
     WHERE x.thread_id = c.id AND x.app_id = c.app_id
  ) r ON TRUE
  -- The latest activity and who did it, from one event.
  LEFT JOIN LATERAL (
    SELECT e.at, e.actor
      FROM (
        SELECT c.created_at AS at, c.author AS actor, c.id AS tie
         WHERE c.deleted_at IS NULL
        UNION ALL
        SELECT y.created_at, y.author, y.id
          FROM wv_comments y
         WHERE y.thread_id = c.id AND y.app_id = c.app_id AND y.deleted_at IS NULL
        UNION ALL
        SELECT (c.metadata -> 'review' ->> 'at')::timestamptz, c.metadata -> 'review' ->> 'by', ''
         WHERE c.metadata -> 'review' ->> 'at' IS NOT NULL
        UNION ALL
        SELECT c.resolved_at, c.resolved_by, ''
         WHERE c.resolved_at IS NOT NULL
      ) e
     ORDER BY e.at DESC, e.tie DESC
     LIMIT 1
  ) la ON TRUE
 WHERE c.is_thread
   AND c.context = 'core.pageComments'
   AND (c.deleted_at IS NULL OR COALESCE(r.live, 0) > 0);
