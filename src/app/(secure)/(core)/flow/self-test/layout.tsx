/* Copyright (c) 2024-present Wayvo Corp. */

import { getConfig, redirect } from '@wayvo-ai/core/server';

// The self-test harness runs DDL on the app database, so it also needs `features.flowSelfTest`
// (never on in a customer deployment). The parent Flow layout already enforces `features.flow`;
// core re-checks the flag in every self-test action too.
export default function FlowSelfTestLayout({ children }: { children: React.ReactNode }) {
  if (getConfig('FlowSelfTestLayout').features?.flowSelfTest !== true) {
    redirect('/access-denied?path=/flow/self-test');
  }

  return children;
}
