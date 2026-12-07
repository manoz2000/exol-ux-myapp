import { APP_DESCRIPTION, APP_NAME } from '@/lib/common/ui-constants';
import { cn } from '@/lib/utils';
import type { Metadata } from 'next';
import { Funnel_Display, Funnel_Sans, Geist_Mono } from 'next/font/google';
import { headers } from 'next/headers';
import { AppThemeProvider } from '@wayvo-ai/core/ui/providers';

import './globals.css';
import { init } from '../lib/server/init/init';

// Exol brand fonts (from exol.com): Funnel Sans for body, Funnel Display for headings.
const funnelSans = Funnel_Sans({ subsets: ['latin'], variable: '--font-funnel-sans', display: 'swap' });

const funnelDisplay = Funnel_Display({ subsets: ['latin'], variable: '--font-funnel-display', display: 'swap' });

const geistMono = Geist_Mono({
  variable: '--font-geist-mono',
  subsets: ['latin'],
});

// Use dynamic metadata to prevent static generation
export async function generateMetadata(): Promise<Metadata> {
  return {
    title: APP_NAME,
    description: APP_DESCRIPTION,
    icons: {
      icon: '/exol-icon.svg',
    },
  };
}

export default async function RootLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  const nonce = (await headers()).get('x-nonce');
  await init();

  return (
    <AppThemeProvider
      nonce={nonce ?? undefined}
      className={cn(funnelSans.variable, funnelDisplay.variable, geistMono.variable)}
    >
      {children}
    </AppThemeProvider>
  );
}

export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';
export const revalidate = 0;
