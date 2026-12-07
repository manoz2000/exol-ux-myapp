/* Copyright (c) 2024-present Wayvo Corp. */

'use client';

import { MetricDetailPage } from '@wayvo-ai/core/ui/admin';
import { use } from 'react';

// Definition, parameters, query text, live preview and usage for one metric. Linked from every
// MetricBadge (chat answers, dashboard widgets). MetricDetailPage renders its own PageShell.
export default function MetricPage({ params }: { params: Promise<{ metricId: string }> }) {
  const { metricId } = use(params);
  return <MetricDetailPage metricId={metricId} />;
}
