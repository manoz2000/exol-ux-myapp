/* Copyright (c) 2024-present Wayvo Corp. */

export { OAuthConsentPage as default } from '@wayvo-ai/core/server/pages';

// Read from this file by Next.js, never from the re-exported module: the interaction's account can
// change between renders, so the page is never cached or prerendered.
export const dynamic = 'force-dynamic';
