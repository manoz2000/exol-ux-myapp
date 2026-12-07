-- Migration: 20261120_managed_access_subject_case.sql
-- requires-feature: scim, managedAccess
--
-- Partner Hub C1, item 9 — the subject-id case rule (contract §16.3 Q-C1-2). Subject ids stay
-- case-sensitive in the contract (option b, no schema change), but the first local user name is the
-- lower-cased subject id, so two ids that differ only in case would map to one account. C0 refused
-- that only at first creation (`subject_id_conflict`). This index makes it impossible for ANY writer,
-- adoption included (whose user name is not derived from the subject): per authority and environment,
-- at most one mapped subject id per case-insensitive value. A violating insert raises 23505 on
-- `wv_managed_subjects_subject_ci`, which the receiver reports as `subject_id_conflict` (block).

CREATE UNIQUE INDEX wv_managed_subjects_subject_ci
  ON wv_managed_subjects (authority, environment, lower(subject_id));
