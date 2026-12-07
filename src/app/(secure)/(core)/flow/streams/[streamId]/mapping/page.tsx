/* Copyright (c) 2024-present Wayvo Corp. */

'use client';

import { FlowStreamMappingPage } from '@wayvo-ai/core/ui/flow';

interface PageProps {
  params: Promise<{ streamId: string }>;
}

export default function Page({ params }: PageProps) {
  return <FlowStreamMappingPage params={params} />;
}
