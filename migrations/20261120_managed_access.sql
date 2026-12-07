-- Migration: 20261120_managed_access.sql
-- requires-feature: scim, managedAccess
--
-- Partner Hub C1 — the managed-provisioning receiver's tables (contract
-- docs/plans/partner-hub/c0-contract.md §1.3, §2, §7, §11, §14). Purely additive: no existing table
-- or row is touched. Gated on `managedAccess` (and `scim`, whose `wv_scim_connectors` the connector
-- binding references), so a standalone deployment gets none of these tables.
--
-- Every subject-keyed table is keyed by the source subject (authority, environment, subject_id),
-- never by email. One Core table set has exactly ONE managed owner (`wv_managed_owner`). Retention:
-- epochs, receipts, mappings and disabled-snapshot policy rows are fences and are never
-- garbage-collected (contract §7.6).
--
-- The column shapes are frozen by the C0 contract and pinned by
-- `src/lib/managed-access/schema/__tests__/migration-parity.live-sql.test.ts`, which compares this
-- file's tables with the proofs' DDL (`schema/managed-tables.ts`, `transport/binding.ts`).

-- The one owning target of this table set (singleton). Claimed at boot.
CREATE TABLE wv_managed_owner (
  singleton    boolean PRIMARY KEY DEFAULT true CHECK (singleton),
  app_id       varchar(40)  NOT NULL,
  authority    varchar(512) NOT NULL,
  environment  varchar(64)  NOT NULL,
  claimed_at   timestamptz  NOT NULL DEFAULT clock_timestamp(),
  claimed_by   varchar(128) NOT NULL
);

-- Per target: every registered source epoch; exactly one accepted, retired ones kept forever.
CREATE TABLE wv_managed_epochs (
  authority      varchar(512) NOT NULL,
  environment    varchar(64)  NOT NULL,
  app_id         varchar(40)  NOT NULL,
  epoch          varchar(64)  NOT NULL,
  status         varchar(16)  NOT NULL CHECK (status IN ('accepted', 'retired')),
  registered_at  timestamptz  NOT NULL,
  registered_by  varchar(128) NOT NULL,
  retired_at     timestamptz,
  reconciled_at  timestamptz,
  PRIMARY KEY (authority, environment, app_id, epoch),
  CHECK ((status = 'retired') = (retired_at IS NOT NULL))
);
CREATE UNIQUE INDEX wv_managed_epochs_one_accepted
  ON wv_managed_epochs (authority, environment, app_id) WHERE status = 'accepted';

-- Subject → local user name. Survives epoch changes; one user has at most one subject.
CREATE TABLE wv_managed_subjects (
  authority      varchar(512) NOT NULL,
  environment    varchar(64)  NOT NULL,
  subject_id     varchar(128) NOT NULL,
  user_name      varchar(128) NOT NULL UNIQUE,
  created_at     timestamptz  NOT NULL,
  created_epoch  varchar(64)  NOT NULL,
  PRIMARY KEY (authority, environment, subject_id)
);

-- Per subject: the applied epoch, revision, checksum, owned-state digest and delivery id.
CREATE TABLE wv_managed_receipts (
  authority          varchar(512) NOT NULL,
  environment        varchar(64)  NOT NULL,
  subject_id         varchar(128) NOT NULL,
  app_id             varchar(40)  NOT NULL,
  epoch              varchar(64)  NOT NULL,
  revision           bigint       NOT NULL CHECK (revision >= 0),
  snapshot_checksum  varchar(80)  NOT NULL,
  owned_digest       varchar(80)  NOT NULL,
  delivery_id        varchar(128) NOT NULL,
  applied_at         timestamptz  NOT NULL,
  PRIMARY KEY (authority, environment, subject_id),
  CONSTRAINT wv_managed_receipts_subject_fk FOREIGN KEY (authority, environment, subject_id)
    REFERENCES wv_managed_subjects (authority, environment, subject_id)
);
-- The inventory's keyset page (one statement per page).
CREATE INDEX wv_managed_receipts_inventory
  ON wv_managed_receipts (authority, environment, app_id, subject_id COLLATE "C");

-- Per subject: owned non-identity state (organization, source status/dates, auth policy).
CREATE TABLE wv_managed_policy (
  authority              varchar(512) NOT NULL,
  environment            varchar(64)  NOT NULL,
  subject_id             varchar(128) NOT NULL,
  organization_id        varchar(128),
  source_active          boolean      NOT NULL,
  app_enabled            boolean      NOT NULL,
  source_start           timestamptz,
  source_end             timestamptz,
  auth_policy_revision   bigint       NOT NULL,
  allowed_auth_methods   jsonb        NOT NULL,
  sessions_not_before    timestamptz,
  PRIMARY KEY (authority, environment, subject_id),
  CONSTRAINT wv_managed_policy_subject_fk FOREIGN KEY (authority, environment, subject_id)
    REFERENCES wv_managed_subjects (authority, environment, subject_id)
);
CREATE INDEX wv_managed_policy_organization
  ON wv_managed_policy (authority, environment, organization_id) WHERE organization_id IS NOT NULL;

-- Canonical managed grants: the only source of a managed user's access (H12).
CREATE TABLE wv_managed_grants (
  authority    varchar(512) NOT NULL,
  environment  varchar(64)  NOT NULL,
  subject_id   varchar(128) NOT NULL,
  grant_id     varchar(128) NOT NULL,
  app_id       varchar(40)  NOT NULL,
  role_key     varchar(128) NOT NULL,
  scope        jsonb        NOT NULL,
  start_date   timestamptz  NOT NULL,
  end_date     timestamptz,
  PRIMARY KEY (authority, environment, subject_id, grant_id),
  CONSTRAINT wv_managed_grants_subject_fk FOREIGN KEY (authority, environment, subject_id)
    REFERENCES wv_managed_subjects (authority, environment, subject_id)
);
CREATE INDEX wv_managed_grants_role ON wv_managed_grants (role_key);

-- App-local emergency deny of a subject or an organization. Never written or cleared by apply. No
-- foreign key: a subject may be denied before it was ever delivered.
CREATE TABLE wv_managed_deny (
  deny_id          varchar(40)  PRIMARY KEY,
  authority        varchar(512) NOT NULL,
  environment      varchar(64)  NOT NULL,
  kind             varchar(16)  NOT NULL CHECK (kind IN ('subject', 'organization')),
  subject_id       varchar(128),
  organization_id  varchar(128),
  reason           varchar(512) NOT NULL,
  created_at       timestamptz  NOT NULL,
  created_by       varchar(128) NOT NULL,
  lifted_at        timestamptz,
  lifted_by        varchar(128),
  CHECK ((kind = 'subject') = (subject_id IS NOT NULL)),
  CHECK ((kind = 'organization') = (organization_id IS NOT NULL))
);
CREATE INDEX wv_managed_deny_live
  ON wv_managed_deny (authority, environment, kind) WHERE lifted_at IS NULL;

-- The connector-to-target binding: an ordinary SCIM connector bound server-side to ONE managed
-- target with the roles it may assign. Written only by the operator actions (core.scim.manage).
-- `expires_at` bounds a rotation's overlap (the old binding stays live until it); `revoked_at` ends
-- it at once. Revoking the SCIM connector itself revokes the managed credential.
CREATE TABLE wv_managed_connectors (
  connector_id    uuid         PRIMARY KEY,
  authority       varchar(512) NOT NULL,
  environment     varchar(64)  NOT NULL,
  app_id          varchar(40)  NOT NULL,
  approved_roles  jsonb        NOT NULL DEFAULT '[]'::jsonb CHECK (jsonb_typeof(approved_roles) = 'array'),
  created_at      timestamptz  NOT NULL DEFAULT clock_timestamp(),
  created_by      varchar(128) NOT NULL,
  revoked_at      timestamptz,
  expires_at      timestamptz,
  rotated_from    uuid,
  CONSTRAINT wv_managed_connectors_scim_fk FOREIGN KEY (connector_id) REFERENCES wv_scim_connectors (id)
);
CREATE INDEX wv_managed_connectors_target
  ON wv_managed_connectors (authority, environment, app_id) WHERE revoked_at IS NULL;

-- Operator-approved adoption manifests (owner decision 3). Hub proposes, an app operator approves
-- in the app; adoption reads the stored item by manifest id + target, never from a request body.
CREATE TABLE wv_managed_adoption_manifests (
  authority        varchar(512) NOT NULL,
  environment      varchar(64)  NOT NULL,
  app_id           varchar(40)  NOT NULL,
  manifest_id      varchar(128) NOT NULL,
  document         jsonb        NOT NULL,
  document_digest  varchar(80)  NOT NULL,
  approved_by      varchar(128) NOT NULL,
  approved_label   varchar(255) NOT NULL,
  approved_at      timestamptz  NOT NULL,
  withdrawn_at     timestamptz,
  withdrawn_by     varchar(128),
  PRIMARY KEY (authority, environment, app_id, manifest_id)
);

-- One row per approved item. A protected (privileged) user's item needs a SEPARATE operator approval
-- (`protected_approved_*`) before it can be adopted. `adopted_at` records the committed adoption.
CREATE TABLE wv_managed_adoption_items (
  authority              varchar(512) NOT NULL,
  environment            varchar(64)  NOT NULL,
  app_id                 varchar(40)  NOT NULL,
  manifest_id            varchar(128) NOT NULL,
  subject_id             varchar(128) NOT NULL,
  user_name              varchar(128) NOT NULL,
  item                   jsonb        NOT NULL,
  protected_user         boolean      NOT NULL,
  protected_approved_by  varchar(128),
  protected_approved_at  timestamptz,
  adopted_at             timestamptz,
  PRIMARY KEY (authority, environment, app_id, manifest_id, subject_id),
  UNIQUE (authority, environment, app_id, manifest_id, user_name),
  CONSTRAINT wv_managed_adoption_items_manifest_fk FOREIGN KEY (authority, environment, app_id, manifest_id)
    REFERENCES wv_managed_adoption_manifests (authority, environment, app_id, manifest_id),
  CHECK ((protected_approved_by IS NULL) = (protected_approved_at IS NULL))
);
