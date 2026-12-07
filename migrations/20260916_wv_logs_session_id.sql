-- Migration: 20260916_wv_logs_session_id.sql
--
-- SCIM stamps logger context as `scim:<connectorId>`. Connector ids are UUIDv7 (36 chars),
-- so the stamped value is 41 chars — one over the original varchar(40). Postgres then
-- rejects the whole 20-row wv_logs INSERT batch (22001). Match wv_ai_invocations.session_id.

ALTER TABLE wv_logs ALTER COLUMN session_id TYPE varchar(128);
