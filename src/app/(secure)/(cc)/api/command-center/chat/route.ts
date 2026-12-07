/* Copyright (c) 2024-present Wayvo Corp. */

import { createCCChatRoute } from '@wayvo-ai/core/server/routes';
import { commandCenter } from '../../../command-center/[domainSlug]/[[...id]]/server/agents';
import { customTools } from '../../../command-center/[domainSlug]/[[...id]]/server/tools';

const handlers = await createCCChatRoute({
  commandCenter,
  tools: customTools,
});

export const POST = handlers.POST;
export const DELETE = handlers.DELETE;
export const PUT = handlers.PUT;
export const runtime = 'nodejs';
export const maxDuration = 60;
