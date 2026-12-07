'use client';

import { usePathname, useRouter } from 'next/navigation';
import { showError } from '@wayvo-ai/core/ui/notifications';
import type { SidebarAction } from '@wayvo-ai/core/ui/navigation';
import { createNewChat } from '@wayvo-ai/core/ui/navigation';

export function useSidebarActions() {
  const router = useRouter();
  const pathname = usePathname();

  return (actionName: SidebarAction, path: string) => {
    switch (actionName) {
      case 'createNewChat': {
        // For command center, stay in the current domain slug
        let newChatPath = path || '/chat';
        if (path === '/command-center') {
          const segments = pathname.split('/').filter(Boolean);
          if (
            segments[0] === 'command-center' &&
            segments.length >= 2 &&
            !['dashboards', 'settings', 'monitoring'].includes(segments[1])
          ) {
            newChatPath = `/command-center/${segments[1]}`;
          }
        }
        createNewChat(router, newChatPath);
        break;
      }
      default:
        showError(`Unknown sidebar action: ${actionName}`);
        break;
    }
  };
}
