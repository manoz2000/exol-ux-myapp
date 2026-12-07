-- Migration: 20261124_managed_end_access_items.sql
-- requires-feature: scim, managedAccess
--
-- Partner Hub C3c, item 2 (decision D3) — the end-access items of an approved adoption manifest: a
-- local account with no Hub person whose access the plan ends. Written by the operator's approval,
-- next to `wv_managed_adoption_items`; read by Hub's `POST /api/managed-access/end-access` by
-- (target, manifest id, user name), never from a request body. A protected account needs its separate
-- approval (`protected_approved_*`) first. `ended_at` records the committed end. Purely additive.

CREATE TABLE wv_managed_end_access_items (
  authority              varchar(512) NOT NULL,
  environment            varchar(64)  NOT NULL,
  app_id                 varchar(40)  NOT NULL,
  manifest_id            varchar(128) NOT NULL,
  user_name              varchar(128) NOT NULL,
  reason                 varchar(512) NOT NULL,
  protected_user         boolean      NOT NULL,
  protected_approved_by  varchar(128),
  protected_approved_at  timestamptz,
  ended_at               timestamptz,
  PRIMARY KEY (authority, environment, app_id, manifest_id, user_name),
  CONSTRAINT wv_managed_end_access_items_manifest_fk FOREIGN KEY (authority, environment, app_id, manifest_id)
    REFERENCES wv_managed_adoption_manifests (authority, environment, app_id, manifest_id)
);
