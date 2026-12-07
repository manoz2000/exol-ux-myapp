/* Copyright (c) 2024-present Wayvo Corp. */

import type { ServerTeam } from '@wayvo-ai/core/ui/navigation';
import { P } from '@/lib/common/permissions';

/**
 * Core's Command Center team with its New Chat entry (`/command-center`, the domain picker) behind the Assistant
 * page's permission (`<appId>.assistant.use`) in place of core's `core.ccDomains.use`.
 *
 * Core also shows the Ask AI page assistant only to holders of `core.ccDomains.use`, so a role given Ask AI alone
 * (`<appId>.pageAssistant.use` + `core.ccDomains.use`) would otherwise get New Chat too. The entry is also
 * the URL's gate (checkPageAccess), so such a user cannot open `/command-center` by hand either. Core's settings and
 * evals pages keep their own permissions.
 */
export function withAssistantNewChat(team: ServerTeam): ServerTeam {
  return {
    ...team,
    oneLevelNav: team.oneLevelNav?.map((item) =>
      item.pagePath === '' ? { ...item, requires: P.assistant.use } : item,
    ),
  };
}
