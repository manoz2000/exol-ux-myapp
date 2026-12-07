'use client';

import { useHideSidebar } from '@wayvo-ai/core/ui/navigation';
import { WorkflowPage, type WorkflowPageProps } from '@wayvo-ai/core/ui/workflows';

export default function Page({ params }: WorkflowPageProps) {
  useHideSidebar();
  return <WorkflowPage params={params} />;
}
