/* Copyright (c) 2024-present Wayvo Corp. */

import { test as base } from '@playwright/test';

export { expect } from '@playwright/test';

/**
 * The app allows each user 60 reads a minute per DataSource (core `dsRead`), and every spec reads as the same user,
 * so a run outpaces it: a list page with a few card clicks is four or five reads. Before each test this waits until
 * fewer than READ_BUDGET DataSource requests (`/api/ds`, any DataSource, so an over-count) were made in the last
 * minute, which leaves any one test room to finish under the limit. Workers run one at a time (playwright.config.ts),
 * so this module's log is the whole run's.
 */
const READ_WINDOW_MS = 60_000;
const READ_BUDGET = 40;
const dsReads: number[] = [];

function readsInWindow(now: number): number {
  while (dsReads.length && dsReads[0] <= now - READ_WINDOW_MS) dsReads.shift();
  return dsReads.length;
}

export const test = base.extend<{ dsReadThrottle: undefined }>({
  dsReadThrottle: [
    async ({ page }, use) => {
      while (readsInWindow(Date.now()) >= READ_BUDGET) {
        await new Promise((resolve) => setTimeout(resolve, dsReads[0] + READ_WINDOW_MS - Date.now() + 100));
      }
      page.on('request', (request) => {
        if (new URL(request.url()).pathname === '/api/ds') dsReads.push(Date.now());
      });
      await use(undefined);
    },
    { auto: true },
  ],
});
