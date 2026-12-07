-- Migration: 20261029_oauth_machine_clients_private_key_jwt.sql
--
-- OAuth machine clients may authenticate with `private_key_jwt` (RFC 7523 client assertion) instead
-- of `client_secret_basic` (plan docs/superpowers/plans/2026-10-28-oauth-machine-clients.md,
-- "Addendum: private_key_jwt"). A key client stores its PUBLIC keys inline (`jwks`, `{ "keys": [...] }`,
-- never a `jwks_uri`: nothing is ever fetched) and no secret; a basic client stores its secret's
-- verifier and no keys. The method is fixed at registration.
--
-- Additive, on a new and small table: the CHECKs are validated at once.

ALTER TABLE wv_oauth_machine_clients
    ADD COLUMN IF NOT EXISTS token_endpoint_auth_method varchar(32) NOT NULL DEFAULT 'client_secret_basic',
    ADD COLUMN IF NOT EXISTS jwks jsonb,
    ALTER COLUMN secret_hash DROP NOT NULL;

ALTER TABLE wv_oauth_machine_clients DROP CONSTRAINT IF EXISTS wv_oauth_machine_clients_auth_method_chk;
ALTER TABLE wv_oauth_machine_clients ADD CONSTRAINT wv_oauth_machine_clients_auth_method_chk
    CHECK (token_endpoint_auth_method IN ('client_secret_basic', 'private_key_jwt'));

ALTER TABLE wv_oauth_machine_clients DROP CONSTRAINT IF EXISTS wv_oauth_machine_clients_credential_chk;
ALTER TABLE wv_oauth_machine_clients ADD CONSTRAINT wv_oauth_machine_clients_credential_chk
    CHECK (
        (token_endpoint_auth_method = 'client_secret_basic'
            AND secret_hash IS NOT NULL AND jwks IS NULL)
        OR (token_endpoint_auth_method = 'private_key_jwt'
            AND jwks IS NOT NULL AND jsonb_typeof(jwks) = 'object'
            AND secret_hash IS NULL
            AND previous_secret_hash IS NULL AND previous_secret_expires_at IS NULL)
    );
