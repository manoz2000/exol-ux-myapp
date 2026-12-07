-- Migration: 20261126_managed_drop_adoption.sql
-- requires-feature: scim, managedAccess
--
-- Partner Hub, Core 2.13.12 — planned adoption is gone: a delivery now links an existing local account with the
-- same email (or the subject's own user name) at once, with no plan or operator approval
-- (`src/lib/managed-access/apply/link-existing.ts`). The tables only that code used are dropped, children before
-- parents: the end-access items and adoption items reference the manifests; the proposals stand alone. Their
-- indexes and constraints go with them. No other table, view, function or policy refers to them.

DROP TABLE IF EXISTS wv_managed_end_access_items;

DROP TABLE IF EXISTS wv_managed_adoption_items;

DROP TABLE IF EXISTS wv_managed_adoption_proposals;

DROP TABLE IF EXISTS wv_managed_adoption_manifests;
