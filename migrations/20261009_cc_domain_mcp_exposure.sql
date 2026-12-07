-- Migration: 20261009_cc_domain_mcp_exposure.sql
-- requires-feature: commandCenter
--
-- MCP exposure of a Command Center domain becomes its own setting, separate from access (spec
-- 2026-10-08-roles-and-permissions-design.md §9.2). Until now the `mcp_user` role code inside
-- cc_domains.allowed_roles was only a marker meaning "reachable over MCP" (src/lib/server/cc/
-- domain-role-match.ts): it never let anyone into a domain. This moves the marker to
-- `mcp_exposed` and removes it from the audience, so allowed_roles holds only real audience roles.
--
-- Meaning is kept: a domain whose only entry was `mcp_user` had an audience of nobody (the marker
-- is removed from both sides of today's match) and keeps an empty audience. Additive and
-- re-runnable: a second run finds no `mcp_user` left to move.

ALTER TABLE cc_domains ADD COLUMN IF NOT EXISTS mcp_exposed boolean NOT NULL DEFAULT false;

UPDATE cc_domains
   SET mcp_exposed = true,
       allowed_roles = array_remove(allowed_roles, 'mcp_user')
 WHERE 'mcp_user' = ANY (allowed_roles);
