-- Migration: 20260822_drop_random_uuid_defaults.sql
--
-- Drop every `DEFAULT gen_random_uuid()` (random UUIDv4) so that ids are always supplied by the
-- application as time-ordered UUIDv7 (`generateUUID()` / DataSource `defaultValue: 'UUID'`).
-- A column with no default and NOT NULL makes a raw INSERT that forgets the id fail loudly
-- instead of silently minting an unsortable v4. See `src/lib/core/common/uuid.ts` and the gate
-- in `src/lib/core/common/__tests__/uuid-v7-coverage.test.ts`.
--
-- Feature-gated tables get their own files (one `requires-feature` per migration):
--   20260822_drop_random_uuid_defaults_flow.sql, 20260822_drop_random_uuid_defaults_cc.sql.

ALTER TABLE wv_workflow_approval_requests ALTER COLUMN id DROP DEFAULT;
ALTER TABLE wv_workflow_approval_decisions ALTER COLUMN id DROP DEFAULT;
ALTER TABLE wv_workflow_schedules ALTER COLUMN id DROP DEFAULT;
ALTER TABLE wv_agent_tool_calls ALTER COLUMN id DROP DEFAULT;
ALTER TABLE wv_agent_tool_calls ALTER COLUMN id SET NOT NULL;
ALTER TABLE wv_chat_schedule ALTER COLUMN chat_id DROP DEFAULT;
