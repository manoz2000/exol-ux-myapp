-- Tool-call audit metadata (spec docs/superpowers/specs/2026-09-27-cc-mcp-client-design.md §4.5).
-- One nullable column on a core platform table, so this migration is NOT feature-gated: a gated
-- migration would add the column at an unpredictable time (see 20260813_ai_audit.sql).
-- persistToolCallAudit names the column only when a caller passes metadata (MCP client calls),
-- so databases without it keep working for every other tool call.

ALTER TABLE wv_agent_tool_calls ADD COLUMN IF NOT EXISTS metadata jsonb;
