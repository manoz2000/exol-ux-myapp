/* Copyright (c) 2024-present Wayvo Corp. */

import { findNonStrictActionInputs } from '@wayvo-ai/core/common';
import { describe, expect, it, vi } from 'vitest';
import { APP_ACTIONS } from '../index';

// Core refuses to boot when an action input holds a non-strict object (or a `.catch()`); this finds the
// same thing without booting. `@wayvo-ai/core/server` does not load under Vitest's node environment, so
// it is stubbed: `defineAction` returns its argument unchanged so the REAL schemas are walked, and every
// other export is a no-op function. The `has` trap answers Vitest's per-export check; `then` stays absent,
// or the stub module would look like a promise.
const { stubBarrel } = vi.hoisted(() => ({
  stubBarrel: (exports: Record<string, unknown> = {}) =>
    new Proxy(exports, {
      has: (_target, key) => key !== 'then',
      get: (target, key) =>
        typeof key === 'string' && key in target
          ? target[key]
          : key === 'then' || typeof key === 'symbol'
            ? undefined
            : () => undefined,
    }),
}));
// Next resolves 'server-only' itself; there is no package for Vitest to load.
vi.mock('server-only', () => ({}));
vi.mock('@wayvo-ai/core/server', () => stubBarrel({ defineAction: (definition: unknown) => definition }));
// Nor does `@wayvo-ai/core/ds`.
vi.mock('@wayvo-ai/core/ds', () => stubBarrel());

describe('APP_ACTIONS', () => {
  it('declares only strict object inputs, and no .catch()', () => {
    expect(findNonStrictActionInputs(APP_ACTIONS)).toEqual([]);
  });
});
