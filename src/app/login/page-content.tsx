/* Copyright (c) 2024-present Wayvo Corp. */

import { LoginForm } from '@/components/login-form';
import { AuthShell } from './auth-shell';

export function LoginPageContent({ oidcLabel }: { oidcLabel?: string }) {
  return (
    <AuthShell>
      <LoginForm oidcLabel={oidcLabel} />
    </AuthShell>
  );
}
