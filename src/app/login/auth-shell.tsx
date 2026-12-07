/* Copyright (c) 2024-present Wayvo Corp. */

import type { ReactNode } from 'react';
import { SignInLanguageToggle } from '@wayvo-ai/core/ui/components';
import { Logo } from './logo';

// Shared chrome for all auth pages (login, password reset): exol.com homepage hero
// (Hero-bg.png + yellow radial glow) and the Exol logo header.
export function AuthShell({ children }: { children: ReactNode }) {
  return (
    <div className="relative flex h-screen flex-col overflow-hidden bg-[#34373F]">
      <div
        aria-hidden
        className="pointer-events-none absolute inset-0 bg-[url('/images/hero-bg.png')] bg-cover bg-top bg-no-repeat"
      />
      <div
        aria-hidden
        className="pointer-events-none absolute inset-0 bg-[radial-gradient(circle_at_75%_40%,rgb(255_242_4/0.4),transparent_55%)]"
      />
      <header className="relative flex shrink-0 items-center justify-between px-8 py-6">
        <Logo />
        <SignInLanguageToggle className="text-white hover:bg-white/10 hover:text-white" />
      </header>
      <main className="relative flex flex-1 items-center justify-center px-6 sm:justify-end sm:pr-24">
        <div className="w-full max-w-md">{children}</div>
      </main>
    </div>
  );
}
