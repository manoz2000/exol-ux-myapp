/* Copyright (c) 2024-present Wayvo Corp. */

import { isFlowEnabled, redirect } from '@wayvo-ai/core/server';

// Gates every /flow/** route on `features.flow` (default false), as core's own Flow layout does —
// hiding the sidebar team alone would leave the pages reachable by direct URL.
export default function FlowLayout({ children }: { children: React.ReactNode }) {
  if (!isFlowEnabled()) {
    redirect('/access-denied?path=/flow');
  }

  return children;
}
