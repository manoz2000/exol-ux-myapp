-- Migration: 20261018_cc_evals_case_no.sql
-- requires-feature: commandCenter
--
-- A per-suite case number (shown as #N), so an attempt, a matrix row or a comparison can be tied
-- back to its case without its UUID. A number is never reused: retiring a case (`is_active = false`)
-- keeps it, and editing one bumps `version` but keeps it. Seed migrations state it, as they state the
-- case id; the column has no default, so a seed that leaves it out fails instead of guessing.
--
-- Existing cases are numbered in the order runs already take them (`created_at, case_id`), so a
-- suite's numbers match the attempt order of its past runs.

ALTER TABLE cc_eval_cases ADD COLUMN IF NOT EXISTS case_no integer;

UPDATE cc_eval_cases c
   SET case_no = n.case_no
  FROM (SELECT case_id, row_number() OVER (PARTITION BY suite_id ORDER BY created_at, case_id)::int AS case_no
          FROM cc_eval_cases) n
 WHERE c.case_id = n.case_id AND c.case_no IS NULL;

ALTER TABLE cc_eval_cases ALTER COLUMN case_no SET NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS cc_eval_cases_suite_case_no_key ON cc_eval_cases (suite_id, case_no);
