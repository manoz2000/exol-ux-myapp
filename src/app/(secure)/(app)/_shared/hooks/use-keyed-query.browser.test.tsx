/* Copyright (c) 2024-present Wayvo Corp. */

import type { Store } from '@wayvo-ai/core/common';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, renderHook } from 'vitest-browser-react';
import { useKeyedQuery } from './use-keyed-query';

afterEach(() => cleanup());

interface Deferred {
  resolve: (failed: boolean) => void;
  reject: () => void;
}

/** A store whose executeQuery calls are settled by the test, as a slow or failing server would. */
function controlledStore() {
  const calls: Deferred[] = [];
  const executeQuery = vi.fn(
    ({ outcome }: { outcome: { failed: boolean } }) =>
      new Promise<void>((resolve, reject) => {
        calls.push({
          resolve: (failed) => {
            outcome.failed = failed;
            resolve();
          },
          reject: () => reject(new Error('network')),
        });
      }),
  );
  return { store: { executeQuery } as unknown as Store<{ id: string }>, calls, executeQuery };
}

describe('useKeyedQuery', () => {
  it('reports loading, then done for the key it ran', async () => {
    const { store, calls, executeQuery } = controlledStore();
    const { result } = await renderHook(() => useKeyedQuery(store, 'A', { match: { id: 'A' } }));
    expect(result.current).toBe('loading');
    expect(executeQuery).toHaveBeenCalledWith(expect.objectContaining({ query: { match: { id: 'A' } }, force: true }));
    calls[0].resolve(false);
    await vi.waitFor(() => expect(result.current).toBe('done'));
  });

  it('reports a failure that core signals through outcome, and a rejected request', async () => {
    const failed = controlledStore();
    const first = await renderHook(() => useKeyedQuery(failed.store, 'A', {}));
    failed.calls[0].resolve(true);
    await vi.waitFor(() => expect(first.result.current).toBe('failed'));

    const rejected = controlledStore();
    const second = await renderHook(() => useKeyedQuery(rejected.store, 'A', {}));
    rejected.calls[0].reject();
    await vi.waitFor(() => expect(second.result.current).toBe('failed'));
  });

  it('is loading again for a new key, and ignores the superseded execution', async () => {
    const { store, calls } = controlledStore();
    const { result, rerender } = await renderHook(
      (props?: { id: string }) => useKeyedQuery(store, props?.id ?? 'A', {}),
      {
        initialProps: { id: 'A' },
      },
    );
    await rerender({ id: 'B' });
    expect(result.current).toBe('loading');
    // A's late answer must not mark B as loaded.
    calls[0].resolve(false);
    await new Promise((resolve) => setTimeout(resolve, 20));
    expect(result.current).toBe('loading');
    calls[1].resolve(false);
    await vi.waitFor(() => expect(result.current).toBe('done'));
  });

  it('does not re-query when only the query object identity changes', async () => {
    const { store, executeQuery } = controlledStore();
    const { rerender } = await renderHook(() => useKeyedQuery(store, 'A', { match: { id: 'A' } }));
    await rerender();
    await rerender();
    expect(executeQuery).toHaveBeenCalledTimes(1);
  });
});
