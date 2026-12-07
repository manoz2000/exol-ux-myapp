/* Copyright (c) 2024-present Wayvo Corp. */

'use client';

import type { Query, Store } from '@wayvo-ai/core/common';
import { useEffect, useRef, useState } from 'react';

export type KeyedQueryStatus = 'loading' | 'done' | 'failed';

/**
 * Runs `query` whenever `key` changes and reports the status of THAT execution. A store keeps its previous rows
 * while a new query is in flight and when one fails (core reports the failure through `outcome`, not the
 * store's error), so callers must not treat "the rows the store holds" as the answer for `key` until this says
 * `done`. A superseded execution never reports.
 */
export function useKeyedQuery<T extends object>(store: Store<T>, key: string, query: Query<T>): KeyedQueryStatus {
  const [state, setState] = useState<{ key: string; status: KeyedQueryStatus }>({ key, status: 'loading' });
  // `query` is a function of `key` for every caller: read the latest through a ref, re-run on the key only
  // (an inline object would otherwise re-query on every render).
  const queryRef = useRef(query);
  queryRef.current = query;
  useEffect(() => {
    const query = queryRef.current;
    let live = true;
    const outcome = { failed: false };
    setState({ key, status: 'loading' });
    store.executeQuery({ query, force: true, outcome }).then(
      () => {
        if (live) setState({ key, status: outcome.failed ? 'failed' : 'done' });
      },
      () => {
        if (live) setState({ key, status: 'failed' });
      },
    );
    return () => {
      live = false;
    };
  }, [store, key]);
  return state.key === key ? state.status : 'loading';
}
