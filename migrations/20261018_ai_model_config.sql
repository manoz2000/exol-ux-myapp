-- Migration: 20261018_ai_model_config.sql
--
-- Administrator-managed AI provider connections, models and Command Center role assignments
-- (plan docs/plans/2026-10-18-admin-ai-provider-model-configuration.md). Additive only: an app that
-- never opens the AI Models page has no rows here and keeps its code configuration
-- (`ServerConfig.configureModelRegistry`) exactly as before.
--
-- Scope. Every row belongs to one configuration scope: `app_id` (the deploying app; several apps
-- can share this database) and `tenant_id`, the extension point for customer tenants. Phase one
-- writes and reads only `tenant_id IS NULL`. Uniqueness is per scope through `COALESCE(tenant_id, '')`
-- (works on every supported Postgres; no `NULLS NOT DISTINCT`). References stay inside one app by
-- composite foreign keys on `(id, app_id)`; the tenant half is enforced by the server code until
-- tenants exist.
--
-- `wv_ai_settings` holds one row per scope: whether the managed configuration is in force
-- (`managed`), the scope's `revision` (bumped by every write; caches and optimistic checks key off
-- it) and the role assignments. A row is created by the first administrator write, never at boot.

CREATE TABLE IF NOT EXISTS wv_ai_provider_connections (
  id                    UUID PRIMARY KEY,
  app_id                VARCHAR(64) NOT NULL,
  tenant_id             VARCHAR(128),
  name                  VARCHAR(128) NOT NULL,
  provider              VARCHAR(40) NOT NULL,
  enabled               BOOLEAN NOT NULL DEFAULT TRUE,
  -- Provider-specific, non-secret options (region, base URL, attribution headers). Validated by the
  -- server against the provider adapter before every write.
  options               JSONB NOT NULL DEFAULT '{}',
  -- 'stored': encrypted in credential_ciphertext; 'environment': the deployment's own credentials
  -- (ANTHROPIC_API_KEY, the AWS credential variables, …); 'none': the provider needs none.
  credential_source     VARCHAR(20) NOT NULL DEFAULT 'stored',
  -- Versioned envelope (`wvk1.<kid>.…`), never returned to a browser.
  credential_ciphertext TEXT,
  credential_updated_by VARCHAR(128),
  credential_updated_at TIMESTAMPTZ,
  created_by            VARCHAR(128) NOT NULL,
  created_at            TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_by            VARCHAR(128) NOT NULL,
  updated_at            TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT wv_ai_provider_connections_id_app_uq UNIQUE (id, app_id),
  CONSTRAINT wv_ai_provider_connections_source_ck CHECK (credential_source IN ('stored', 'environment', 'none')),
  CONSTRAINT wv_ai_provider_connections_ciphertext_ck CHECK (
    credential_source = 'stored' OR credential_ciphertext IS NULL
  ),
  CONSTRAINT wv_ai_provider_connections_options_size CHECK (octet_length(options::text) <= 8192)
);

CREATE UNIQUE INDEX IF NOT EXISTS wv_ai_provider_connections_name_uq
  ON wv_ai_provider_connections (app_id, (COALESCE(tenant_id, '')), (lower(name)));

CREATE TABLE IF NOT EXISTS wv_ai_models (
  id                UUID PRIMARY KEY,
  app_id            VARCHAR(64) NOT NULL,
  tenant_id         VARCHAR(128),
  connection_id     UUID NOT NULL,
  -- The id the chat model picker sends and chats remember (e.g. `claude-haiku-5-5`). Unique per scope.
  model_key         VARCHAR(64) NOT NULL,
  -- The provider's own model id (e.g. `claude-haiku-5-5`, `us.anthropic.claude-haiku-5-5`).
  provider_model_id VARCHAR(200) NOT NULL,
  name              VARCHAR(128) NOT NULL,
  description       VARCHAR(256) NOT NULL DEFAULT '',
  capabilities      TEXT[] NOT NULL DEFAULT '{}',
  effort            VARCHAR(10),
  -- `ModelEconomics` (prices per 1M tokens, context limits); NULL = unpriced.
  economics         JSONB,
  enabled           BOOLEAN NOT NULL DEFAULT TRUE,
  in_picker         BOOLEAN NOT NULL DEFAULT FALSE,
  picker_order      INTEGER NOT NULL DEFAULT 0,
  created_by        VARCHAR(128) NOT NULL,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_by        VARCHAR(128) NOT NULL,
  updated_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT wv_ai_models_id_app_uq UNIQUE (id, app_id),
  CONSTRAINT wv_ai_models_connection_fk FOREIGN KEY (connection_id, app_id)
    REFERENCES wv_ai_provider_connections (id, app_id) ON DELETE RESTRICT,
  CONSTRAINT wv_ai_models_effort_ck CHECK (effort IS NULL OR effort IN ('low', 'medium', 'high', 'xhigh', 'max')),
  CONSTRAINT wv_ai_models_economics_size CHECK (economics IS NULL OR octet_length(economics::text) <= 2048)
);

CREATE UNIQUE INDEX IF NOT EXISTS wv_ai_models_key_uq
  ON wv_ai_models (app_id, (COALESCE(tenant_id, '')), model_key);
CREATE INDEX IF NOT EXISTS wv_ai_models_connection_idx ON wv_ai_models (connection_id);

CREATE TABLE IF NOT EXISTS wv_ai_settings (
  id                      UUID PRIMARY KEY,
  app_id                  VARCHAR(64) NOT NULL,
  tenant_id               VARCHAR(128),
  managed                 BOOLEAN NOT NULL DEFAULT FALSE,
  revision                BIGINT NOT NULL DEFAULT 0,
  chat_default_model_id   UUID,
  fast_model_id           UUID,
  smart_model_id          UUID,
  extract_model_id        UUID,
  picker_default_model_id UUID,
  created_by              VARCHAR(128) NOT NULL,
  created_at              TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_by              VARCHAR(128) NOT NULL,
  updated_at              TIMESTAMPTZ NOT NULL DEFAULT now(),
  -- An assigned model cannot be deleted out from under its role (ON DELETE RESTRICT), and cannot be
  -- another app's model.
  CONSTRAINT wv_ai_settings_chat_default_fk FOREIGN KEY (chat_default_model_id, app_id)
    REFERENCES wv_ai_models (id, app_id) ON DELETE RESTRICT,
  CONSTRAINT wv_ai_settings_fast_fk FOREIGN KEY (fast_model_id, app_id)
    REFERENCES wv_ai_models (id, app_id) ON DELETE RESTRICT,
  CONSTRAINT wv_ai_settings_smart_fk FOREIGN KEY (smart_model_id, app_id)
    REFERENCES wv_ai_models (id, app_id) ON DELETE RESTRICT,
  CONSTRAINT wv_ai_settings_extract_fk FOREIGN KEY (extract_model_id, app_id)
    REFERENCES wv_ai_models (id, app_id) ON DELETE RESTRICT,
  CONSTRAINT wv_ai_settings_picker_default_fk FOREIGN KEY (picker_default_model_id, app_id)
    REFERENCES wv_ai_models (id, app_id) ON DELETE RESTRICT
);

CREATE UNIQUE INDEX IF NOT EXISTS wv_ai_settings_scope_uq
  ON wv_ai_settings (app_id, (COALESCE(tenant_id, '')));
