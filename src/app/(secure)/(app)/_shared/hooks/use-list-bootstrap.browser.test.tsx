/* Copyright (c) 2024-present Wayvo Corp. */

import type { Store } from '@wayvo-ai/core/common';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { cleanup, renderHook } from 'vitest-browser-react';

/** A list row with the one attribute the default filter names. */
interface Row {
  lastActivityAt: string;
}

const saved = vi.hoisted(() => ({ views: [] as Array<{ isDefault: boolean; owner: string }> }));

// One instance, as core's useStore returns for the same key.
const savedViewsStore = vi.hoisted(() => ({ executeQuery: async () => undefined, dbList: () => saved.views }));
vi.mock('@wayvo-ai/core/client', () => ({ useStore: () => savedViewsStore }));
vi.mock('@wayvo-ai/core/ui/components', () => ({ useClientSession: () => ({ userName: 'ops.user' }) }));
vi.mock('@wayvo-ai/core/hooks', () => ({ useURLStringState: vi.fn() }));

const defaultFilters = () => [{ lastActivityAt: { thisweek: '2026-10-11T00:00:00.000Z' } }];

function listStore(initialFilters: unknown[] = []) {
  let filters = initialFilters;
  const executeQuery = vi.fn(async () => undefined);
  const store = {
    smartSearchFilters: () => filters,
    setSmartSearchFilters: vi.fn((next: unknown[]) => {
      filters = next;
    }),
    executeQuery,
  };
  return { store: store as unknown as Store<Row>, raw: store };
}

/** A fresh module per test: the "once per app session" flag lives at module level. */
async function load() {
  vi.resetModules();
  return (await import('./use-list-bootstrap')).useListBootstrap;
}

beforeEach(() => {
  saved.views = [];
});
afterEach(() => cleanup());

describe('useListBootstrap', () => {
  it('adds the page default when the user has no default view, then reads', async () => {
    const useListBootstrap = await load();
    const { store, raw } = listStore();
    const { result } = await renderHook(() => useListBootstrap({ store, pageId: 'p', itemId: 'i', defaultFilters }));
    await vi.waitFor(() => expect(result.current).toBe(true));
    expect(raw.setSmartSearchFilters).toHaveBeenCalledTimes(1);
    expect(Object.keys((raw.smartSearchFilters()[0] ?? {}) as object)).toEqual(['lastActivityAt']);
    expect(raw.executeQuery).toHaveBeenCalledWith({ force: true });
  });

  it('leaves the filters to core when the user has a default view', async () => {
    const useListBootstrap = await load();
    saved.views = [{ isDefault: true, owner: 'ops.user' }];
    const { store, raw } = listStore();
    const { result } = await renderHook(() => useListBootstrap({ store, pageId: 'p', itemId: 'i', defaultFilters }));
    await vi.waitFor(() => expect(result.current).toBe(true));
    expect(raw.setSmartSearchFilters).not.toHaveBeenCalled();
  });

  it('keeps filters the user already set, and applies the default only once per session', async () => {
    const useListBootstrap = await load();
    const first = listStore([{ scacCode: { is: 'JBHT' } }]);
    const one = await renderHook(() =>
      useListBootstrap({ store: first.store, pageId: 'p', itemId: 'i', defaultFilters }),
    );
    await vi.waitFor(() => expect(one.result.current).toBe(true));
    expect(first.raw.setSmartSearchFilters).not.toHaveBeenCalled();

    // Back from a detail page with every filter removed: still no default, but a fresh forced read.
    const second = listStore([]);
    const two = await renderHook(() =>
      useListBootstrap({ store: second.store, pageId: 'p', itemId: 'i', defaultFilters }),
    );
    await vi.waitFor(() => expect(two.result.current).toBe(true));
    expect(second.raw.setSmartSearchFilters).not.toHaveBeenCalled();
    expect(second.raw.executeQuery).toHaveBeenCalledWith({ force: true });
  });

  it('applies each page its own default once', async () => {
    const useListBootstrap = await load();
    const first = listStore();
    const one = await renderHook(() =>
      useListBootstrap({ store: first.store, pageId: 'a', itemId: 'i', defaultFilters }),
    );
    await vi.waitFor(() => expect(one.result.current).toBe(true));
    const second = listStore();
    const two = await renderHook(() =>
      useListBootstrap({ store: second.store, pageId: 'b', itemId: 'i', defaultFilters }),
    );
    await vi.waitFor(() => expect(two.result.current).toBe(true));
    expect(first.raw.setSmartSearchFilters).toHaveBeenCalledTimes(1);
    expect(second.raw.setSmartSearchFilters).toHaveBeenCalledTimes(1);
  });
});
