-- Migration: 20261031_users_name_parts.sql
--
-- Name parts for the global user row. Written by SCIM the same way as email and display_name;
-- display_name stays what the app shows. Ungated: wv_users exists in every app whether or not SCIM is
-- on. Nullable and additive, with no backfill: display_name cannot be split reliably, so an existing
-- user has no parts until an IdP sends them.

ALTER TABLE wv_users ADD COLUMN given_name varchar(128);
ALTER TABLE wv_users ADD COLUMN middle_name varchar(128);
ALTER TABLE wv_users ADD COLUMN family_name varchar(128);
