/* Copyright (c) 2024-present Wayvo Corp. */

import { ResetPasswordForm } from '@/components/reset-password-form';
import { AuthShell } from '../auth-shell';

export function ResetPasswordPageContent() {
  return (
    <AuthShell>
      <ResetPasswordForm />
    </AuthShell>
  );
}
