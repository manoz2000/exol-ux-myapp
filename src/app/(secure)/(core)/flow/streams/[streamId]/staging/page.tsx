/* Copyright (c) 2024-present Wayvo Corp. */

'use client';

import { FlowStreamStagingPage } from '@wayvo-ai/core/ui/flow';

interface PageProps {
  params: Promise<{ streamId: string }>;
}

export default function Page({ params }: PageProps) {
  return <FlowStreamStagingPage params={params} />;
}
