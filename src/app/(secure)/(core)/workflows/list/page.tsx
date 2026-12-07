/* Copyright (c) 2024-present Wayvo Corp. */

import type { Metadata } from 'next';
import { APP_NAME } from '@/lib/common/ui-constants';
import { WorkflowsListPage } from '@wayvo-ai/core/ui/workflows';

export const metadata: Metadata = {
  title: `Workflows | ${APP_NAME}`,
  description: `Manage and automate your ${APP_NAME} workflows`,
};

export default function Page() {
  return <WorkflowsListPage />;
}
