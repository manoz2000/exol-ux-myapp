/* Copyright (c) 2024-present Wayvo Corp. */

'use client';

import { FlowConnectionStreamsPage } from '@wayvo-ai/core/ui/flow';

interface PageProps {
  params: Promise<{ connectionId: string }>;
}

export default function Page({ params }: PageProps) {
  return <FlowConnectionStreamsPage params={params} />;
}
