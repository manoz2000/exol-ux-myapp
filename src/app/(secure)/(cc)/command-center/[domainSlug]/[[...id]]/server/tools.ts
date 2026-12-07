/* Copyright (c) 2024-present Wayvo Corp. */

import type { WayvoTool } from '@wayvo-ai/core/ai';

// App-specific Command Center tools, on top of core's. None yet: the agent is read-only.
export const customTools: Record<string, WayvoTool<any, any>> = {};
