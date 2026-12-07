/* Copyright (c) 2024-present Wayvo Corp. */

import { CORE_ROLES, definePermissions } from '@wayvo-ai/core/common';
import { APP_ID } from './app-id';

/**
 * The app's permissions. The template ships only the assistant's; add a category per feature area, and the
 * app's own roles with `defineRoles` when it needs any beyond core's.
 */
export const P = definePermissions({
  area: APP_ID,
  title: 'ExolUX',
  categories: {
    assistant: {
      title: 'Assistant',
      resources: {
        assistant: {
          title: 'ExolUX assistant',
          permissions: {
            use: {
              title: 'Use the Assistant page',
              description:
                'Open the Assistant (Command Center) page and chat with the ExolUX agent there; includes Ask AI on pages.',
              implies: ['pageAssistant.use'],
              defaultRoles: [CORE_ROLES.admin, CORE_ROLES.app_admin],
            },
          },
        },
        // Ask AI on the app's pages (core's page assistant) without the Assistant page in the menu. The agent
        // requires this, so both surfaces chat with it; the Assistant page's menu entry requires `assistant.use`.
        // Core still shows the Ask AI button only to holders of core.ccDomains.use.
        pageAssistant: {
          title: 'Ask AI on pages',
          permissions: {
            use: {
              title: 'Ask AI on pages',
              description: 'Ask the ExolUX agent about the page you are on, from the Ask AI button.',
              // Everyone with assistant.use already holds it through the implication.
              defaultRoles: [CORE_ROLES.admin, CORE_ROLES.app_admin],
            },
          },
        },
      },
    },
  },
});
