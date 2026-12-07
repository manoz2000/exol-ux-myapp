'use client';
/* Copyright (c) 2024-present Wayvo Corp. */

import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { NewPasswordForm } from '@/components/new-password-form';
import { isValidPasswordResetTokenAction } from '@/components/login-actions';
import { getErrorMessage, isErrorResponse, type ValidPasswordResetTokenType } from '@wayvo-ai/core/common';
import { showError } from '@wayvo-ai/core/ui/notifications';
import Link from 'next/link';
import { useEffect, useState } from 'react';
import { AuthShell } from '../../auth-shell';

export function ResetPasswordConfirmationContent({ token }: { token: string }) {
  const [isValid, setIsValid] = useState<ValidPasswordResetTokenType | false | null>(null);

  useEffect(() => {
    async function checkIsValid() {
      const result = await isValidPasswordResetTokenAction(token);
      if (isErrorResponse(result)) {
        showError(result.message);
        setIsValid(false);
      } else {
        setIsValid(result);
      }
    }
    checkIsValid().catch((error) => {
      showError(getErrorMessage(error));
      setIsValid(false);
    });
  }, [token]);

  return (
    <AuthShell>
      {isValid === null ? (
        <Card className="border-none bg-black/50 text-white backdrop-blur-md">
          <CardContent className="py-10 text-center text-white/70">Validating reset link…</CardContent>
        </Card>
      ) : isValid ? (
        <NewPasswordForm token={token} />
      ) : (
        <Card className="border-none bg-black/50 text-white backdrop-blur-md">
          <CardHeader>
            <CardTitle>Link expired or invalid</CardTitle>
          </CardHeader>
          <CardContent className="flex flex-col gap-4 text-white/80">
            <p>This reset link is no longer valid. Request a new one to continue.</p>
            <Link prefetch={false} href="/login/reset-password" className="text-primary text-sm hover:underline">
              Request a new link
            </Link>
            <Link prefetch={false} href="/login" className="text-primary text-sm hover:underline">
              Back to login
            </Link>
          </CardContent>
        </Card>
      )}
    </AuthShell>
  );
}
