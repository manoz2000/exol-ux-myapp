-- Migration: 20261124_managed_adoption_proposals.sql
-- requires-feature: scim, managedAccess
--
-- Partner Hub C3c, item 1 (decisions D1, D2) — the adoption proposal inbox. Hub delivers a proposed
-- manifest to `PUT /api/managed-access/adoption-proposals/{manifestId}`; an app operator approves or
-- rejects it in the app; Hub polls `GET …/{manifestId}` for the outcome. Approval copies the document
-- into `wv_managed_adoption_manifests` / `_items` in the same transaction, so adoption reads exactly
-- what C1 stored. A changed document under the same id replaces it only while `proposed`.
-- `decided_label` is the operator's display label (no id or email). Purely additive.

CREATE TABLE wv_managed_adoption_proposals (
  authority        varchar(512) NOT NULL,
  environment      varchar(64)  NOT NULL,
  app_id           varchar(40)  NOT NULL,
  manifest_id      varchar(128) NOT NULL,
  document         jsonb        NOT NULL,
  document_digest  varchar(80)  NOT NULL,
  status           varchar(16)  NOT NULL,
  reason           varchar(512),
  decided_label    varchar(255),
  decided_at       timestamptz,
  received_at      timestamptz  NOT NULL,
  PRIMARY KEY (authority, environment, app_id, manifest_id),
  CONSTRAINT wv_managed_adoption_proposals_status_ck
    CHECK (status IN ('proposed', 'approved', 'rejected', 'withdrawn')),
  CONSTRAINT wv_managed_adoption_proposals_reason_ck CHECK ((status = 'rejected') = (reason IS NOT NULL))
);

CREATE INDEX wv_managed_adoption_proposals_status
  ON wv_managed_adoption_proposals (authority, environment, app_id, status, received_at);
