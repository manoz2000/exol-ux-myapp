/* Copyright (c) 2024-present Wayvo Corp. */

import type { Metadata } from 'next';
import { APP_NAME } from '@/lib/common/ui-constants';
import { PendingApprovalsPage } from '@wayvo-ai/core/ui/workflows';

export const metadata: Metadata = {
  title: `Pending approvals | ${APP_NAME}`,
  description: `Review and act on workflow approval requests`,
};

export default function Page() {
  return <PendingApprovalsPage />;
}
