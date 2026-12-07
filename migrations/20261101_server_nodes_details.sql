-- Migration: 20261101_server_nodes_details.sql

-- Each process's last reported details, so the Health page can show any node: a browser cannot choose
-- which process answers /api/health, and API and worker processes do not serve it.
ALTER TABLE wv_server_nodes ADD COLUMN IF NOT EXISTS details JSONB;

-- The sampled process's server modes, comma separated, for the Memory Samples node picker. Samples
-- outlive their wv_server_nodes row by weeks. Null on samples written before this column existed.
ALTER TABLE wv_memory_samples ADD COLUMN IF NOT EXISTS modes VARCHAR(32);
