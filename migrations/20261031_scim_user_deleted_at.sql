-- Migration: 20261031_scim_user_deleted_at.sql
-- requires-feature: scim
--
-- A SCIM DELETE of a User is now distinct from a deactivation. `deleted_at` marks a resource the IdP
-- deleted: it reads as 404 on the wire, but the row stays, inactive, so the per-app sign-in gate keeps
-- refusing the user and a later POST can restore it. `attributes` holds the profile attributes the
-- IdP asserted that have no home on wv_users (phone, address, title, the enterprise extension). It is
-- read by the SCIM protocol handlers only, is on no DataSource, and is cleared on DELETE.
-- Both columns are nullable and additive, so older core on the same schema is unaffected.

ALTER TABLE wv_scim_resources ADD COLUMN deleted_at timestamptz;
ALTER TABLE wv_scim_resources ADD COLUMN attributes jsonb;
