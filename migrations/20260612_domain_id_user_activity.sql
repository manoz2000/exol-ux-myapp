-- Migration: 20260612_domain_id_user_activity.sql
--
-- Adds a nullable domain_id column to wv_user_activity so Command Center
-- audit rows ('Access Denied', 'CC Interaction') can be filtered by domain.
-- Additive and nullable: non-CC activity (page views, action/datasource
-- denials outside a domain) simply leaves it null.

ALTER TABLE wv_user_activity
  ADD COLUMN IF NOT EXISTS domain_id uuid;

CREATE INDEX IF NOT EXISTS wv_user_activity_n9 ON wv_user_activity (domain_id);
