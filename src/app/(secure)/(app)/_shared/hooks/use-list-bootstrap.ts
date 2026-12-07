/* Copyright (c) 2024-present Wayvo Corp. */

'use client';

import { useStore } from '@wayvo-ai/core/client';
import type { Filters, SavedSearch, Store } from '@wayvo-ai/core/common';
import { useClientSession } from '@wayvo-ai/core/ui/components';
import { useEffect, useRef, useState } from 'react';

/**
 * Each list's default filter is added once per app session (keyed by page). The list store outlives the page, so
 * coming back from a detail page keeps whatever the user set, including no filters at all.
 */
const defaultFiltersApplied = new Set<string>();

/**
 * Opens the list: waits for the user's saved views (core's PageLayoutTemplate loads them into this same store),
 * then adds the default filter only when the user has no default view of their own and set no filters — a filter
 * added any earlier would make core skip the user's default view. Always ends with a forced read, so a list coming
 * back from a detail page never shows rows older than the KPI counts it is paired with.
 *
 * Returns true once the first read has been issued; later re-queries wait for it.
 */
export function useListBootstrap<T extends object>({
  store,
  pageId,
  itemId,
  defaultFilters,
}: {
  store: Store<T>;
  pageId: string;
  itemId: string;
  /** The page's default smart-search filters, built when they are applied. */
  defaultFilters: () => Filters<T>;
}): boolean {
  const { userName } = useClientSession();
  // Read through a ref: an inline function must not re-run the bootstrap.
  const defaultFiltersRef = useRef(defaultFilters);
  defaultFiltersRef.current = defaultFilters;
  // Same key as core's useSavedViews, so this is the store it fills and the query below is deduplicated.
  const savedViews = useStore<SavedSearch<T>>({
    datasourceId: 'SavedSearch',
    page: 'default',
    alias: pageId + itemId,
    limit: 2000,
  });
  const [ready, setReady] = useState(false);

  useEffect(() => {
    let live = true;
    void (async () => {
      if (!defaultFiltersApplied.has(pageId)) {
        await savedViews.executeQuery({ query: { data: { pageId, itemId } } });
        if (!live) return;
        const hasDefaultView = savedViews.dbList().some((view) => view.isDefault && view.owner === userName);
        if (!hasDefaultView && store.smartSearchFilters().length === 0) {
          store.setSmartSearchFilters(defaultFiltersRef.current());
        }
        defaultFiltersApplied.add(pageId);
      }
      if (!live) return;
      await store.executeQuery({ force: true });
      if (live) setReady(true);
    })();
    return () => {
      live = false;
    };
  }, [store, savedViews, pageId, itemId, userName]);

  return ready;
}
