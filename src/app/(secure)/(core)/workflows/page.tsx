/* Copyright (c) 2024-present Wayvo Corp. */

import { redirect } from 'next/navigation';

export const dynamic = 'force-dynamic';

export default async function WorkflowsPage() {
  redirect('/workflows/list');
}
