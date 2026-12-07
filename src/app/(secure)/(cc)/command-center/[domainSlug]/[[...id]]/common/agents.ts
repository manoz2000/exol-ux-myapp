/* Copyright (c) 2024-present Wayvo Corp. */

import type { ChatAgentUIType } from '@wayvo-ai/core/common';
import { P } from '@/lib/common/permissions';

export type AgentType = 'commandCenter';

export const clientAgentConfigs: Record<AgentType, ChatAgentUIType> = {
  commandCenter: {
    name: 'ExolUX',
    description: 'Agent that answers questions about the data in ExolUX',
    // The Assistant page and Ask AI on pages both chat with this agent; assistant.use implies it.
    requires: P.pageAssistant.use,
  },
};
