/* Copyright (c) 2024-present Wayvo Corp. */

import type { Metadata } from 'next';
import { AuditLogPage } from '@wayvo-ai/core/ui/admin';
import { APP_NAME } from '@/lib/common/ui-constants';

export const metadata: Metadata = { title: `Audit Log | Admin | ${APP_NAME}` };

export default function Page() {
  return <AuditLogPage />;
}
