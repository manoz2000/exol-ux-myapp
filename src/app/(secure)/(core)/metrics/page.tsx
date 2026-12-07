/* Copyright (c) 2024-present Wayvo Corp. */

'use client';

import { MetricsIndexPage } from '@wayvo-ai/core/ui/admin';

// Catalog of every metric the signed-in user may run (src/lib/server/metrics). Mounted at the
// default `/metrics` base path, so `getMetricPath` / MetricBadge links resolve without
// `configureMetrics`. MetricsIndexPage renders its own PageShell.
export default function MetricsPage() {
  return <MetricsIndexPage />;
}
