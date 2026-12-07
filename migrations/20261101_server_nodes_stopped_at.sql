-- Migration: 20261101_server_nodes_stopped_at.sql

-- Set when a process shuts down cleanly, so the Health page shows it offline at once rather than
-- after three minutes without a heartbeat. A crashed process leaves it NULL.
ALTER TABLE wv_server_nodes ADD COLUMN IF NOT EXISTS stopped_at TIMESTAMPTZ;
