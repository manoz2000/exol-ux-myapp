/* Copyright (c) 2024-present Wayvo Corp. */

'use client';

import { PageShell } from '@wayvo-ai/core/ui/components';
import dynamic from 'next/dynamic';

const PageContent = dynamic(() => import('./page-content'), { ssr: false });

export default function HomePage() {
  return (
    <PageShell title="Home" noPadding>
      <PageContent />
    </PageShell>
  );
}
