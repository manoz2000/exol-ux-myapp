-- Migration: 20261017_cc_domains_page_routes.sql
-- requires-feature: commandCenter
--
-- Page assistant (spec docs/superpowers/specs/2026-10-17-cc-page-assistant-design.md §4): the app
-- pages a domain answers for, as path patterns (`/invoices/**`). The assistant panel resolves the
-- page the user is on to the most specific matching domain; a page may still name its domain in code.
-- Additive: existing domains match no page until an admin adds patterns.

ALTER TABLE cc_domains ADD COLUMN IF NOT EXISTS page_routes text[] NOT NULL DEFAULT '{}'::text[];
