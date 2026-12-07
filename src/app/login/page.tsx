/* Copyright (c) 2024-present Wayvo Corp. */

import { auth } from '@wayvo-ai/core/auth';
import { PublicIntlProvider } from '@wayvo-ai/core/i18n';
import { getPublicI18n } from '@wayvo-ai/core/server';
import { redirect } from 'next/navigation';
import { LoginPageContent } from './page-content';

export default async function LoginPage({ searchParams }: { searchParams: Promise<{ sourceUrl?: string }> }) {
  const session = await auth(true);
  const { sourceUrl = '/' } = await searchParams;

  if (session) {
    redirect(sourceUrl);
    return null;
  }
  if (process.env.CLOUDIO_LOGIN_URL) {
    redirect(process.env.CLOUDIO_LOGIN_URL);
    return null;
  }

  return (
    <PublicIntlProvider i18n={await getPublicI18n()}>
      <LoginPageContent oidcLabel={getOidcLabel()} />
    </PublicIntlProvider>
  );
}

/**
 * The OIDC (Okta) button's label, or undefined when OIDC sign-in is not configured. Read per request from the
 * server environment rather than core's build-time NEXT_PUBLIC_OIDC_AUTH_ENABLED: the image carries no
 * NEXT_PUBLIC_* values, so one build serves every environment.
 */
function getOidcLabel() {
  const { OIDC_ISSUER, OIDC_CLIENT_ID, OIDC_CLIENT_SECRET, OIDC_LABEL } = process.env;
  if (!OIDC_ISSUER || !OIDC_CLIENT_ID || !OIDC_CLIENT_SECRET) {
    return undefined;
  }
  return OIDC_LABEL || 'Sign in with Okta';
}
