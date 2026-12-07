/* Copyright (c) 2024-present Wayvo Corp. */

import { describe, expect, it } from 'vitest';

/**
 * Canary for the browser project's Next-compatibility layer in `vitest.config.ts` and
 * `setup.browser.ts` (server-action stubs, the `process` shim, core's lazily imported packages).
 * App components import these barrels, so if a `@wayvo-ai/core` upgrade makes one of them
 * unloadable under Vite this fails here, by name, instead of inside an unrelated component test.
 */
describe('@wayvo-ai/core barrels load in the browser project', () => {
  it('common', async () => {
    const mod = await import('@wayvo-ai/core/common');
    expect(typeof mod.generateUUID).toBe('function');
  });

  it('client', async () => {
    const mod = await import('@wayvo-ai/core/client');
    expect(typeof mod.useStore).toBe('function');
  });

  it('providers and hooks share session functions', async () => {
    const providers = await import('@wayvo-ai/core/ui/providers');
    const components = await import('@wayvo-ai/core/ui/components');
    const hooks = await import('@wayvo-ai/core/hooks');
    expect(providers.useClientSession).toBe(components.useClientSession);
    expect(typeof hooks.usePermission).toBe('function');
    expect(typeof hooks.useMissingPermission).toBe('function');
  });

  it('ui/components', async () => {
    const mod = await import('@wayvo-ai/core/ui/components');
    expect(typeof mod.PageShell).toBe('function');
  });
});
