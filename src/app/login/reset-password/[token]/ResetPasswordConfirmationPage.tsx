'use client';
/* Copyright (c) 2024-present Wayvo Corp. */

import { use } from 'react';
import { ResetPasswordConfirmationContent } from './page-content';

export function ResetPasswordConfirmationPage({ params }: { params: Promise<{ token: string }> }) {
  const { token } = use(params);
  return <ResetPasswordConfirmationContent token={token} />;
}
