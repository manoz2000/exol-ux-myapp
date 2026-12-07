-- Migration: 20260921_drop_wv_deployments.sql
--
-- The admin Deployments page, its actions (deployAction, triggerDeploymentBuild, …), the
-- Deployments / DeploymentHistory DataSources and the `/api/p/deployments` route are gone:
-- deployments run from the deploy portal (`dp_deployments`, `dp_deployment_history`), which
-- already holds a copy of this data. Nothing reads or writes these two tables any more.
--
-- Safe on a shared schema: older core touches them only from that hidden page and that
-- uncalled route — never at startup, from a job, or through a view or foreign key.
-- No CASCADE on purpose: an unknown dependent object should fail this file, not vanish with it.

DROP TABLE IF EXISTS wv_deployment_history;
DROP TABLE IF EXISTS wv_deployments;
