-- Migration: 20261125_broker_client_registry.sql
-- requires-feature: broker
--
-- Partner Hub C6 (decision D3) — the broker's last seen effective client list (config plus the app's
-- `clients` hook), one row per app. A node that reads a list whose digest differs from the row's
-- updates the row with a compare-and-set on the old digest; only the node that wins records
-- `integration.broker.clients_changed`, so one change is audited once, not once per node. `clients`
-- holds the public registration fields only (ids, names, URLs, auth method, whether a secretRef is
-- set), never a secret or a secretRef value. Purely additive.

CREATE TABLE wv_broker_client_registry (
  app_id      varchar(64)  NOT NULL PRIMARY KEY,
  digest      varchar(64)  NOT NULL,
  clients     jsonb        NOT NULL,
  changed_at  timestamptz  NOT NULL DEFAULT now()
);
