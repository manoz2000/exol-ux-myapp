/* Copyright (c) 2024-present Wayvo Corp. */

import type { Metadata } from 'next';

export const metadata: Metadata = {
  robots: { index: false, follow: false },
};

export { PublicTinyUrlRedirectPage as default } from '@wayvo-ai/core/server/pages';
