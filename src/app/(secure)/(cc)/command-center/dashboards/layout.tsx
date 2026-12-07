/* Copyright (c) 2024-present Wayvo Corp. */
import { isCommandCenterDashboardEnabled, redirect } from '@wayvo-ai/core/server';

export default function DashboardsLayout({ children }: { children: React.ReactNode }) {
  if (!isCommandCenterDashboardEnabled()) {
    redirect('/access-denied?path=/command-center/dashboards');
  }

  return <>{children}</>;
}
