/* Copyright (c) 2024-present Wayvo Corp. */

import type { ChatMessage, GuardrailContext } from '@wayvo-ai/core/common';
import { createCommandCenter, type CommandCenterAgent } from '@wayvo-ai/core/ai';
import { commandCenterPrompt } from './prompt';
import { customTools } from './tools';
import { P } from '@/lib/common/permissions';

async function ragGuardrail(message: ChatMessage, context: GuardrailContext): Promise<string | null> {
  if (message.parts.some((part) => part.type === 'text' && part.text.includes('delete'))) {
    return `${context.session.user.name} - You are not allowed to delete data`;
  }
  return null;
}

const commandCenterAgent: CommandCenterAgent = {
  id: 'commandCenter',
  name: 'ExolUX',
  description: 'Agent that answers questions about the data in ExolUX',
  // The Assistant page and Ask AI on pages both chat with this agent; assistant.use implies it.
  requires: P.pageAssistant.use,
  prompt: commandCenterPrompt,
  tools: customTools,
  guardrails: [ragGuardrail],
  capabilities: {
    memory: {
      enabled: true,
      scopes: ['user', 'role', 'org'],
      autoExtract: true,
      tools: { saveMemory: true, recallMemory: true },
    },
    knowledgeBase: {
      enabled: true,
      tools: { searchKnowledgeBase: true },
    },
    scheduling: true,
  },
  allowAdminSkills: true,
};

export const commandCenter = createCommandCenter({
  agents: [commandCenterAgent],
  defaultAgent: 'commandCenter',
  memory: {
    scoringWeights: { similarity: 0.6, recency: 0.2, usage: 0.2 },
    maxPerScope: 5,
    similarityThreshold: 0.65,
  },
  knowledgeBase: {
    maxChunks: 10,
    similarityThreshold: 0.65,
  },
});
