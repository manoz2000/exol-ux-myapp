-- Migration: 20261122_broker.sql
-- requires-feature: broker
--
-- Partner Hub C3 — broker mode (the authority that signs people in for every managed app). Only the
-- app that turns `broker.enabled` on (Partner Hub) ever creates these tables. Purely additive; no
-- existing table is read or changed. Brief docs/plans/partner-hub/c3-brief.md §4 A.
--
-- Isolation from Core's MCP/OAuth server: the broker's oidc-provider artifacts live in
-- `wv_broker_store`, never `wv_oauth_store`, so no OAuth sweep, revocation or cleanup ever reads
-- them, and no broker code reads `wv_oauth_store`.

-- oidc-provider artifacts (Session, Interaction, Grant, AuthorizationCode, AccessToken,
-- ReplayDetection, …). Token models store sha256(id) as `id`, never the bearer value.
CREATE TABLE wv_broker_store (
  model       varchar(48)  NOT NULL,
  id          varchar(128) NOT NULL,
  payload     jsonb        NOT NULL,
  grant_id    varchar(128),
  uid         varchar(128),
  account_id  varchar(128),
  expires_at  timestamptz,
  consumed_at timestamptz,
  created_at  timestamptz  NOT NULL DEFAULT now(),
  PRIMARY KEY (model, id)
);
CREATE INDEX wv_broker_store_grant ON wv_broker_store (grant_id) WHERE grant_id IS NOT NULL;
CREATE INDEX wv_broker_store_uid ON wv_broker_store (model, uid) WHERE uid IS NOT NULL;
CREATE INDEX wv_broker_store_account ON wv_broker_store (model, account_id) WHERE account_id IS NOT NULL;
CREATE INDEX wv_broker_store_expiry ON wv_broker_store (expires_at) WHERE expires_at IS NOT NULL;

-- Signing keys. One `active` key signs; `next` keys are published ahead of a rotation and
-- `retired` keys stay published (verification only) until they are pruned. Private keys are
-- encrypted envelopes, never plain JWKs.
CREATE TABLE wv_broker_keys (
  kid          varchar(64)  PRIMARY KEY,
  status       varchar(8)   NOT NULL CHECK (status IN ('next', 'active', 'retired')),
  alg          varchar(16)  NOT NULL,
  private_jwk  text         NOT NULL,
  public_jwk   jsonb        NOT NULL,
  created_at   timestamptz  NOT NULL DEFAULT now(),
  activated_at timestamptz,
  retired_at   timestamptz
);
CREATE UNIQUE INDEX wv_broker_keys_one_active ON wv_broker_keys ((status)) WHERE status = 'active';

-- One row per Hub sign-in: how the person authenticated and under which organization policy
-- revision. Linked to the oidc-provider Session uid when the interaction resumes (`session_uid`).
-- Every code issuance re-checks it against the current policy.
CREATE TABLE wv_broker_logins (
  login_id        varchar(64)  PRIMARY KEY,
  session_uid     varchar(128) UNIQUE,
  person_id       varchar(128) NOT NULL,
  organization_id varchar(128) NOT NULL,
  method          varchar(16)  NOT NULL CHECK (method IN ('sso', 'password')),
  second_factor   varchar(8)   NOT NULL CHECK (second_factor IN ('totp', 'email', 'recovery', 'none', 'idp')),
  connection_id   varchar(128),
  policy_revision bigint       NOT NULL,
  auth_time       timestamptz  NOT NULL,
  created_at      timestamptz  NOT NULL DEFAULT now(),
  ended_at        timestamptz
);
CREATE INDEX wv_broker_logins_person ON wv_broker_logins (person_id) WHERE ended_at IS NULL;

-- Central credentials (credential organizations only). Hashes and secrets never leave this table:
-- no read path returns `password_hash`, `previous_hashes` or `totp_secret`.
CREATE TABLE wv_broker_credentials (
  person_id             varchar(128) PRIMARY KEY,
  organization_id       varchar(128) NOT NULL,
  password_hash         text,
  previous_hashes       text[]       NOT NULL DEFAULT '{}',
  password_set_at       timestamptz,
  second_factor         varchar(8)   CHECK (second_factor IN ('totp', 'email', 'none')),
  totp_secret           text,
  totp_last_step        bigint,
  enrolled_at           timestamptz,
  email_verify_required boolean      NOT NULL DEFAULT false,
  failed_attempts       integer      NOT NULL DEFAULT 0,
  locked_until          timestamptz,
  updated_at            timestamptz  NOT NULL DEFAULT now()
);

-- Single-use recovery codes (sha256 of the normalized code).
CREATE TABLE wv_broker_recovery_codes (
  person_id  varchar(128) NOT NULL,
  code_hash  varchar(64)  NOT NULL,
  created_at timestamptz  NOT NULL DEFAULT now(),
  used_at    timestamptz,
  PRIMARY KEY (person_id, code_hash)
);

-- Purpose-bound single-use tokens: invitations, password resets, email verification, email
-- sign-in codes, secret-submission links and restricted onboarding sessions. Only sha256 of the
-- token is stored. A token is valid once: `consumed_at`, `replaced_at` and `expires_at` all end it,
-- and the visitor cannot tell which.
CREATE TABLE wv_broker_tokens (
  token_hash      varchar(64)  PRIMARY KEY,
  purpose         varchar(24)  NOT NULL CHECK (purpose IN
                    ('invitation', 'onboarding', 'password_reset', 'email_verify', 'email_code', 'secret_submit')),
  person_id       varchar(128),
  organization_id varchar(128),
  connection_id   varchar(128),
  bound_to        varchar(128),
  payload         jsonb        NOT NULL DEFAULT '{}',
  attempts        integer      NOT NULL DEFAULT 0,
  created_by      varchar(128),
  created_at      timestamptz  NOT NULL DEFAULT now(),
  expires_at      timestamptz  NOT NULL,
  consumed_at     timestamptz,
  replaced_at     timestamptz
);
-- At most one live invitation per person: issuing a new one replaces the old one.
CREATE UNIQUE INDEX wv_broker_tokens_live_invitation ON wv_broker_tokens (person_id)
  WHERE purpose = 'invitation' AND consumed_at IS NULL AND replaced_at IS NULL;
CREATE INDEX wv_broker_tokens_person ON wv_broker_tokens (purpose, person_id);
CREATE INDEX wv_broker_tokens_expiry ON wv_broker_tokens (expires_at);
