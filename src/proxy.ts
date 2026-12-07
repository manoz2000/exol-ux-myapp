/* Copyright (c) 2024-present Wayvo Corp. */

import type { NextRequest } from 'next/server';
import { init } from './lib/server/init/init';
import { createProxyInit, proxyCore } from '@wayvo-ai/core/server';

const ensureInitialized = createProxyInit(init);

export default async function proxy(req: NextRequest) {
  await ensureInitialized();

  return proxyCore(req);
}

export const config = {
  matcher: [
    '/((?!api/auth|robots.txt|.well-known/appspecific|.*\\.png$|.*\\.jpg$|.*\\.jpeg$|.*\\.ico$|.*\\.webp$|.*\\.svg$).*)',
  ],
};
