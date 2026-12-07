-- Migration: 20260917_cc_kb_document_object_generation.sql
-- requires-feature: commandCenter
--
-- The object generation the malware-scan gate approved for ingestion
-- (spec: docs/superpowers/specs/2026-09-16-gcs-object-store-design.md §5.6.1).
-- Written only by the KB scan-gate job, in the same UPDATE that sets status = 'pending'.
-- Always NULL on S3. On GCS, wayvo-rs reads exactly this generation.
-- Nullable and additive: older core versions sharing this schema are unaffected.
--
-- REQUIRED ON S3 AND GCS ALIKE. The scan-gate job writes this column on every promotion and the
-- wayvo-rs recovery scanner selects it, so apply this before an updated core or wayvo-rs runs
-- against the database. Every consuming app carries a BYTE-IDENTICAL copy: runMigrations exits on a
-- checksum mismatch, and the metro-one apps share one schema.

ALTER TABLE cc_kb_documents ADD COLUMN IF NOT EXISTS object_generation text;
