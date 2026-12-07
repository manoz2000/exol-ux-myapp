-- Migration: 20261018_cc_evals_proposals.sql
-- requires-feature: commandCenter
--
-- Eval cases proposed from a chat. A Command Center user turns an answer into a proposed case
-- (`proposeEvalCaseFromChat`); a reviewer approves it, after editing the question, the golden SQL and
-- the difficulty, or rejects it with a reason, on the Proposals page. A proposed or rejected case is
-- a `cc_eval_cases` row that runs never take:
--
-- - `status` is 'proposed', 'approved' or 'rejected'. Every existing row, and every row a seed or
--   the Cases DataSource writes, is 'approved' (the default).
-- - Only an approved case is active (`cc_eval_cases_active_is_approved`), and runs take active cases.
-- - A case is numbered when it is approved, so a rejected proposal never takes a `#N`. An approved
--   case still always has one (`cc_eval_cases_approved_has_case_no`): a seed that leaves it out fails.
-- - One open or approved case per chat message (`cc_eval_cases_origin_message_key`); once rejected,
--   the message can be proposed again.

ALTER TABLE cc_eval_cases
  ADD COLUMN IF NOT EXISTS status varchar(16) NOT NULL DEFAULT 'approved',
  ADD COLUMN IF NOT EXISTS proposed_by varchar(128),
  ADD COLUMN IF NOT EXISTS proposed_at timestamptz,
  ADD COLUMN IF NOT EXISTS proposal_note text,
  ADD COLUMN IF NOT EXISTS reviewed_by varchar(128),
  ADD COLUMN IF NOT EXISTS reviewed_at timestamptz,
  ADD COLUMN IF NOT EXISTS rejected_reason text;

ALTER TABLE cc_eval_cases DROP CONSTRAINT IF EXISTS cc_eval_cases_status_check;
ALTER TABLE cc_eval_cases
  ADD CONSTRAINT cc_eval_cases_status_check CHECK (status IN ('proposed', 'approved', 'rejected'));

ALTER TABLE cc_eval_cases DROP CONSTRAINT IF EXISTS cc_eval_cases_active_is_approved;
ALTER TABLE cc_eval_cases
  ADD CONSTRAINT cc_eval_cases_active_is_approved CHECK (status = 'approved' OR NOT is_active);

ALTER TABLE cc_eval_cases ALTER COLUMN case_no DROP NOT NULL;

ALTER TABLE cc_eval_cases DROP CONSTRAINT IF EXISTS cc_eval_cases_approved_has_case_no;
ALTER TABLE cc_eval_cases
  ADD CONSTRAINT cc_eval_cases_approved_has_case_no CHECK (status <> 'approved' OR case_no IS NOT NULL);

CREATE UNIQUE INDEX IF NOT EXISTS cc_eval_cases_origin_message_key
  ON cc_eval_cases (app_id, origin_message_id)
  WHERE origin_message_id IS NOT NULL AND status <> 'rejected';

CREATE INDEX IF NOT EXISTS cc_eval_cases_proposed_idx ON cc_eval_cases (app_id, proposed_at)
  WHERE status = 'proposed';
