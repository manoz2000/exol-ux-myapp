import type { ReactNode } from 'react';
import { WorkflowLayout } from '@wayvo-ai/core/ui/workflows';

type Props = {
  children: ReactNode;
};

export default function Layout({ children }: Props) {
  return <WorkflowLayout>{children}</WorkflowLayout>;
}
