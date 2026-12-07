-- Migration: 20260925_oauth_activity_session_id.sql
--
-- An OAuth bearer request's `session.id` is its grant id: oidc-provider 9.12.2's opaque nanoid,
-- 43 characters. `wv_user_activity.session_id` was varchar(40), so any activity logged on an OAuth
-- request (the OAuth `signOut`, every `/api` action or DataSource call made with a bearer) failed
-- with 22001 — and a failed INSERT drops the WHOLE flushed batch, other users' rows included.
-- Widen to 128, matching wv_logs.session_id (20260916) and wv_ai_invocations.session_id.
--
-- Additive and safe for every app sharing the schema: widening a varchar rewrites no rows and older
-- code writing shorter values keeps working. No other column receives these ids: wv_user_sessions
-- keys never hold an OAuth grant id, the cross-app `oauth:<grantId>` source id lands only in jsonb
-- metadata, and the MCP `mcp:o:` form is 40 characters by construction.

ALTER TABLE wv_user_activity ALTER COLUMN session_id TYPE varchar(128);
