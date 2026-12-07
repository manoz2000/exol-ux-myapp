/* Copyright (c) 2024-present Wayvo Corp. */
'use client';
import { use } from 'react';
import { DashboardDetailPage } from '@wayvo-ai/core/ui/command-center';
export default function Page({ params }: { params: Promise<{ id: string }> }) {
  const { id } = use(params);
  return <DashboardDetailPage dashboardId={id} />;
}
