import { isFlowEnabled } from '@wayvo-ai/core/server';
import { adminPortal, flowPortal, getCommandCenterPortal, workflowPortal } from '@wayvo-ai/core/server/sidebar';
import type { ServerTeam } from '@wayvo-ai/core/ui/navigation';
import { appPortal } from './modules/appPortal';
import { withAssistantNewChat } from './modules/commandCenterTeam';

// appPortal is the app's own nav. getCommandCenterPortal() stays so the rich CC chat sidebar activates on
// /command-center; adminPortal keeps the core admin console reachable from the team switcher.
// flowPortal only joins when `features.flow` is on (default off); its nav entries are also
// what makes the /flow/** pages pass the sidebar access check.
export const teams: ServerTeam[] = [
  // New Chat needs the Assistant page's permission, not just core.ccDomains.use (which Ask AI alone also needs).
  withAssistantNewChat(getCommandCenterPortal()),
  appPortal,
  adminPortal,
  workflowPortal,
  ...(isFlowEnabled() ? [flowPortal] : []),
];
