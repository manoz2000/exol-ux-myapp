'use client';

import {
  commandCenterGetAgentGreetingUI,
  commandCenterGetAgentSuggestionsUI,
  commandCenterGetToolUI,
} from '@/app/(secure)/(cc)/command-center/[domainSlug]/[[...id]]/cc-chat-registry';
import { clientAgentConfigs as commandCenterChatAgents } from '@/app/(secure)/(cc)/command-center/[domainSlug]/[[...id]]/common/agents';
import { ChatProvider, SidebarHistory } from '@wayvo-ai/core/ui/chat';
import type { Team } from '@wayvo-ai/core/ui/navigation';
import { usePathname } from 'next/navigation';

function useCommandCenterChatPageRoute(): string {
  const pathname = usePathname();
  const segments = pathname.split('/').filter(Boolean);
  const slug = segments.length >= 2 && segments[0] === 'command-center' ? segments[1] : undefined;
  return slug && !['dashboards', 'settings', 'monitoring'].includes(slug)
    ? `/command-center/${slug}`
    : '/command-center';
}

export function AppSidebarContent({ activeTeam }: { activeTeam: Team }) {
  const commandCenterPageRoute = useCommandCenterChatPageRoute();

  if (!activeTeam) {
    return null;
  }

  if (activeTeam.teamPath === '/command-center') {
    return (
      <ChatProvider
        api="/api/command-center/chat"
        source="chat"
        getToolUI={commandCenterGetToolUI as never}
        getAgentSuggestionsUI={commandCenterGetAgentSuggestionsUI as never}
        getAgentGreetingUI={commandCenterGetAgentGreetingUI as never}
        pageRoute={commandCenterPageRoute}
        pageTitle="ExolUX"
        defaultChatAgent="commandCenter"
        chatAgents={commandCenterChatAgents}
      >
        <SidebarHistory />
      </ChatProvider>
    );
  }

  return null;
}
