/* Copyright (c) 2024-present Wayvo Corp. */

import type { AnyMetricDefinition } from '@wayvo-ai/core/common';

/**
 * Every metric this app registers. Passed to `ServerConfig.metrics`; core validates the list at
 * boot (`validateMetricDefinitions`) and syncs it into `wv_metrics` after migrations when
 * `features.metrics.enabled` is on. Metric ids are stable identifiers — renaming one breaks
 * pinned dashboard widgets. None yet.
 */
export const metrics: AnyMetricDefinition[] = [];
