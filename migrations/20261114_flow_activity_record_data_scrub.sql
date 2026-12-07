-- Migration: 20261114_flow_activity_record_data_scrub.sql
--
-- Flow environments (docs/superpowers/plans/2026-11-13-flow-environments.md, D5 "Retained copies",
-- "History"): remove source-record values from the activity history.
--
-- wv_user_activity is permanent and readable with core.userActivity.view alone. Until this release
-- it kept, for every Flow DataSource query, the filters and their bound values, and for every Flow
-- action, its parameters. A search for a source record id, an error message or a cursor value is
-- therefore stored there in plain text, as are the record ids passed to the replay, error-resolve
-- and staging-record actions. From this release on the write path replaces those values before
-- the row is written (FlowDataSources' redactQueryActivity, and secretParams on the actions).
--
-- Past rows carry no environment, so every Flow row is scrubbed, production or not. What is kept:
-- who ran what, when, on which DataSource or action, the row count, the elapsed time and, for a
-- query, its SQL text (values are bound parameters, never in the text).
--
-- Not gated on features.flow: wv_user_activity is a core table, and an app that had Flow on and
-- has since switched it off still holds these rows. An app that never used Flow updates nothing.
-- wv_user_activity_archive holds daily counts only (no metadata), so it has nothing to scrub.
-- Runs once. Re-running would change nothing: the keys it removes are gone.

-- 1. Flow DataSource queries: metadata = { query, sql, params, finalQuery? }.
UPDATE wv_user_activity
   SET metadata = (metadata - 'query' - 'finalQuery' - 'params')
                  || jsonb_build_object('recordDataScrubbed', true)
 WHERE event_type = 'Query'
   AND (
         data_source IN ('FlowBoards', 'FlowConnections', 'FlowStreams', 'FlowRuns', 'FlowRunSteps',
                         'FlowErrors', 'FlowMappings', 'FlowStagingRecords')
      OR event_id IN ('FlowBoards', 'FlowConnections', 'FlowStreams', 'FlowRuns', 'FlowRunSteps',
                      'FlowErrors', 'FlowMappings', 'FlowStagingRecords')
       )
   AND jsonb_typeof(metadata) = 'object'
   AND metadata ?| ARRAY['query', 'finalQuery', 'params'];

-- 2. Flow actions called through /api/action: metadata = { params: [...] }.
UPDATE wv_user_activity
   SET metadata = (metadata - 'params') || jsonb_build_object('recordDataScrubbed', true)
 WHERE event_type = 'Action'
   AND event_id IN (
         'getFlowConnectorTypes', 'getFlowEnvironments', 'getFlowConnectionConfig', 'testFlowConnection',
         'discoverFlowStreams', 'discoverFlowTargetTables', 'checkFlowTargetTables',
         'generateFlowTargetTable', 'getFlowTargetColumns', 'previewFlowStream', 'runFlowBoardNow',
         'runFlowStreamNow', 'cancelFlowRun', 'retryFlowRun', 'resetFlowCursor', 'deleteFlowStream',
         'purgeFlowStagingRecords', 'duplicateFlowStream', 'releaseFlowStreamStaging', 'getFlowRunDetail',
         'getActiveFlowBoardRuns', 'getFlowStreamHealth', 'activateFlowMapping', 'archiveFlowMapping',
         'replayFlowRecords', 'countFlowStreamBackfill', 'countFlowConnectionArchivedStaging',
         'backfillFlowStreamFromStaging', 'previewFlowMapping', 'getFlowErrorGroups',
         'resolveFlowErrorGroup', 'getFlowStagingSummary', 'getFlowStagingRecord',
         'getFlowStreamPromotionDraft', 'getFlowBoardPromotionDraft', 'getFlowStreamPromotionDrift',
         'getFlowSelfTestStatus', 'setupFlowSelfTest', 'setFlowSelfTestMapping',
         'mutateFlowSelfTestSource', 'verifyFlowSelfTest', 'teardownFlowSelfTest'
       )
   AND jsonb_typeof(metadata) = 'object'
   AND metadata ? 'params';
