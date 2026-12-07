-- Migration: 20261031_durable_execution_identity.sql
-- requires-feature: durable
-- NULL preserves the existing human-owned run contract.
ALTER TABLE wv_durable_run ADD COLUMN IF NOT EXISTS execution_identity jsonb;
