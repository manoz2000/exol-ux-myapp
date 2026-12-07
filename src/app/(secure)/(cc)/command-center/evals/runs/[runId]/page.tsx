/* Copyright (c) 2024-present Wayvo Corp. */
'use client';
import { EvalRunDetailPage } from '@wayvo-ai/core/ui/command-center';
import { use } from 'react';

export default function Page({ params }: { params: Promise<{ runId: string }> }) {
  const { runId } = use(params);
  return <EvalRunDetailPage runId={runId} />;
}
