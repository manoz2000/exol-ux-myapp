-- Migration: 20261129_user_second_factor.sql
--
-- Two-factor sign-in for `wv_users` (plan docs/superpowers/plans/2026-11-23-two-factor-sign-in.md):
-- an authenticator app (TOTP) or an email code after a password, with recovery codes.
--
-- The factor rows belong to the person, not to an app: `wv_users` is shared by every app on the
-- database, and so is a person's authenticator. A sign-in challenge belongs to the app that issued it.
-- Additive; three new tables, no change to an existing one.

-- One row per user who enrolled an authenticator, opted in, set a preference or failed a check.
CREATE TABLE IF NOT EXISTS wv_user_second_factors (
    user_name        varchar(128) NOT NULL REFERENCES wv_users(user_name) ON DELETE CASCADE,
    -- Encrypted with AAD `wayvo-user-totp|<user_name>`. NULL until an enrolment is confirmed.
    totp_secret      text,
    -- The encrypted secret of an enrolment in progress (QR shown, first code not yet entered).
    totp_pending     text,
    -- Replay guard: the last accepted TOTP time step.
    totp_last_step   bigint,
    totp_enrolled_at timestamptz,
    preferred_method varchar(10),
    -- The user turned two-factor sign-in on (`signIn.secondFactor.mode: optional`).
    enabled          boolean     NOT NULL DEFAULT false,
    failed_attempts  integer     NOT NULL DEFAULT 0,
    locked_until     timestamptz,
    created_at       timestamptz NOT NULL DEFAULT now(),
    updated_at       timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT wv_user_second_factors_pk PRIMARY KEY (user_name),
    CONSTRAINT wv_user_second_factors_method_chk CHECK (preferred_method IS NULL OR preferred_method IN ('totp', 'email'))
);

-- Single-use recovery codes, sha256 of the normalised code. Issued with an authenticator enrolment.
CREATE TABLE IF NOT EXISTS wv_user_recovery_codes (
    user_name varchar(128) NOT NULL REFERENCES wv_users(user_name) ON DELETE CASCADE,
    code_hash char(64)     NOT NULL,
    used_at   timestamptz,
    CONSTRAINT wv_user_recovery_codes_pk PRIMARY KEY (user_name, code_hash)
);

-- A password (or magic link) that passed but has no session yet. Short-lived and single use; bound to
-- the browser by an HttpOnly cookie whose sha256 is `nonce_hash` (a mobile client holds the nonce).
CREATE TABLE IF NOT EXISTS wv_sign_in_challenges (
    id                    varchar(40)  NOT NULL,
    app_id                varchar(40)  NOT NULL,
    user_name             varchar(128) NOT NULL REFERENCES wv_users(user_name) ON DELETE CASCADE,
    nonce_hash            char(64)     NOT NULL,
    auth_method           varchar(20)  NOT NULL,
    -- The OAuth reauth record this sign-in is for (consumed only once the factor passes).
    reauth_id             varchar(64),
    -- Plain-object session metadata carried to the session row (the magic link's).
    session_metadata      jsonb,
    is_mobile             boolean      NOT NULL DEFAULT false,
    -- The methods this challenge accepts ('totp', 'email', 'recovery'), decided when it was created.
    methods               varchar(10)[] NOT NULL,
    preferred_method      varchar(10),
    -- The user must enrol an authenticator before the session (no usable factor yet).
    enroll_required       boolean      NOT NULL DEFAULT false,
    -- sha256 of the user's password_hash when the challenge was created: any password change since
    -- (a reset, a forced change, an administrator) kills the challenge.
    password_fingerprint  char(64)     NOT NULL,
    email_code_hash       char(64),
    email_code_expires_at timestamptz,
    email_codes_sent      integer      NOT NULL DEFAULT 0,
    -- Wrong codes against this challenge (all methods).
    attempts              integer      NOT NULL DEFAULT 0,
    expires_at            timestamptz  NOT NULL,
    consumed_at           timestamptz,
    created_at            timestamptz  NOT NULL DEFAULT now(),
    CONSTRAINT wv_sign_in_challenges_pk PRIMARY KEY (id),
    CONSTRAINT wv_sign_in_challenges_method_chk CHECK (auth_method IN ('password', 'magic-link'))
);

-- Per-user budgets (email codes sent, wrong tries) are sums over a user's recent challenges.
CREATE INDEX IF NOT EXISTS wv_sign_in_challenges_user_idx ON wv_sign_in_challenges (user_name, created_at);
CREATE INDEX IF NOT EXISTS wv_sign_in_challenges_expiry_idx ON wv_sign_in_challenges (expires_at);
