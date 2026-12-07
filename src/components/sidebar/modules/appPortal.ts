/* Copyright (c) 2024-present Wayvo Corp. */

import { AUTHENTICATED } from '@wayvo-ai/core/common';
import type { ServerTeam } from '@wayvo-ai/core/ui/navigation';

/**
 * The app's own navigation. `teamPath` is empty, so each `pagePath` is an absolute route. A page must be listed
 * here (or under `modules`) to pass `checkPageAccess`, which prefix-matches nav paths; guard each entry with the
 * page's permission from `@/lib/common/permissions`.
 */
export const appPortal: ServerTeam = {
  name: 'ExolUX',
  logo: 'MiniLogo',
  teamPath: '',
  oneLevelNav: [
    {
      title: 'Home',
      pagePath: '/home',
      icon: 'Home',
      requires: AUTHENTICATED,
    },
  ],
  modules: [],
};
