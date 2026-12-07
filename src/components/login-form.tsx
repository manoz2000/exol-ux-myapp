'use client';

import { Button } from '@/components/ui/button';
import { Card, CardContent, CardFooter } from '@/components/ui/card';
import { Input } from '@/components/ui/input';
import { cn } from '@/lib/utils';

import Link from 'next/link';
import { useSearchParams } from 'next/navigation';
import { KeyRound } from 'lucide-react';
import { useActionState, useEffect, useId, useRef, useState } from 'react';
import { toast } from 'sonner';
import { PasswordInput } from '@wayvo-ai/core/ui/components';
import { usePublicText } from '@wayvo-ai/core/i18n';
import { authenticateAction } from './login-actions';

export const loginFieldStyles = cn(
  'w-full rounded-md border-primary bg-black text-white placeholder:text-white placeholder:opacity-80 focus-visible:border-primary focus-visible:ring-primary/50',
);

export const loginButtonStyles = cn(
  'w-full bg-primary font-semibold text-primary-foreground transition-colors hover:bg-primary-hover',
);

interface LoginFormProps extends React.ComponentProps<'div'> {
  /** Label of the OIDC (Okta) sign-in button; the button is hidden when unset. */
  oidcLabel?: string;
}

export function LoginForm({ className, oidcLabel, ...props }: LoginFormProps) {
  const [result, dispatch] = useActionState(authenticateAction, undefined);
  // Core's sign-in text, in the visitor's language (English without core's PublicIntlProvider).
  const t = usePublicText();
  const searchParams = useSearchParams();
  // Store sourceUrl in a ref to persist it through form submission
  const sourceUrlRef = useRef<string>(searchParams.get('sourceUrl') ?? '/');
  const userId = useId();
  const [userName, setUserName] = useState('');
  const [password, setPassword] = useState('');

  // Update ref when searchParams changes to ensure we have the latest sourceUrl
  useEffect(() => {
    const sourceUrl = searchParams.get('sourceUrl') ?? '/';
    if (sourceUrl !== sourceUrlRef.current) {
      sourceUrlRef.current = sourceUrl;
    }
  }, [searchParams]);

  useEffect(() => {
    if (result) {
      if (result.status === 'ERROR') {
        toast.error(result.message);
      } else {
        toast.success(t('signIn.success'));
        const redirectUrl = sourceUrlRef.current;
        // Use window.location.href for a hard redirect to ensure it's not intercepted
        window.location.href = redirectUrl;
      }
    }
  }, [result, t]);

  if (result && result.status !== 'ERROR') {
    return null;
  }

  return (
    <form action={dispatch}>
      <input type="hidden" name="sourceUrl" value={sourceUrlRef.current} />
      <Card className="border-none bg-black/50 text-white backdrop-blur-md">
        <CardContent className="min-h-[300px] space-y-4">
          <div className={cn('flex flex-col gap-6 rounded', className)} {...props}>
            <div className="flex flex-col gap-6">
              <span className="mx-auto font-light font-title-light text-4xl">{t('signIn.title')}</span>
              <div className="grid gap-3">
                <div className="relative flex w-full items-center justify-between">
                  <Input
                    name="userName"
                    id={userId}
                    placeholder={t('signIn.userName')}
                    className={loginFieldStyles}
                    required
                    minLength={2}
                    autoComplete="username"
                    data-testid="email-input"
                    autoFocus
                    value={userName}
                    onChange={(e) => setUserName(e.target.value)}
                  />
                </div>
              </div>
              <div className="grid gap-3">
                <PasswordInput
                  labelOnTop
                  autoComplete="current-password"
                  name="password"
                  dataTestId="password-input"
                  minLength={5}
                  placeholder={t('signIn.password')}
                  inputClassName={loginFieldStyles}
                  value={password}
                  onChange={(value) => setPassword(value ?? '')}
                />
                <div className="relative flex w-full items-center justify-end">
                  <Link prefetch={false} href="/login/reset-password" className="text-sm hover:underline">
                    {t('signIn.trouble')}
                  </Link>
                </div>
              </div>
              <p className="mb-4 text-white/50 text-xs">
                {t.rich('signIn.agreeTerms', {
                  terms: (chunks) => (
                    <Link prefetch={false} href="https://www.wayvo.ai/terms">
                      <u className="cursor-pointer">{chunks}</u>
                    </Link>
                  ),
                  privacy: (chunks) => (
                    <Link prefetch={false} href="https://www.wayvo.ai/privacy">
                      <u className="cursor-pointer">{chunks}</u>
                    </Link>
                  ),
                })}
              </p>
            </div>
          </div>
        </CardContent>
        <CardFooter className="flex flex-col space-y-4">
          <Button
            activityId="login-form-sign-in"
            type="submit"
            className={loginButtonStyles}
            data-testid="sign-in-button"
          >
            {t('signIn.submit')}
          </Button>
          {oidcLabel && (
            <>
              <div className="flex w-full items-center gap-3">
                <div className="h-px flex-1 bg-white/20" />
                <span className="text-sm text-white/60">{t('signIn.or')}</span>
                <div className="h-px flex-1 bg-white/20" />
              </div>
              <Button
                type="button"
                variant="outline"
                className="w-full border-white/20 bg-white! text-black! hover:bg-white/90!"
                // A full page load: the route answers with a redirect to the identity provider and sets the flow cookie.
                onClick={() =>
                  window.location.assign(`/api/auth/oidc?returnUrl=${encodeURIComponent(sourceUrlRef.current)}`)
                }
                data-testid="oidc-sign-in-button"
              >
                <KeyRound className="mr-2 size-5" />
                {oidcLabel}
              </Button>
            </>
          )}
        </CardFooter>
      </Card>
    </form>
  );
}
