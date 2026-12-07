/* Copyright (c) 2024-present Wayvo Corp. */

import type { Metadata } from 'next';
import { APP_NAME } from '@/lib/common/ui-constants';
import { ApprovalRequestPage } from '@wayvo-ai/core/ui/workflows';

export const metadata: Metadata = {
  title: `Approval request | ${APP_NAME}`,
  description: `Review and approve or reject a workflow approval request`,
};

interface PageProps {
  params: Promise<{ approvalRequestId: string }>;
}

export default function Page({ params }: PageProps) {
  return <ApprovalRequestPage params={params} />;
}
