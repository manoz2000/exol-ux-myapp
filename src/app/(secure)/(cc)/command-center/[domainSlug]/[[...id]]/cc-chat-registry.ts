/* Copyright (c) 2024-present Wayvo Corp. */

import {
  createGreetingRegistry,
  createSuggestionsRegistry,
  createToolUIRegistry,
} from '@wayvo-ai/core/ui/command-center/registry';

// The app's Command Center UI: tool components, starter questions and greeting, keyed by tool or agent id.
// Empty in the template, so core's defaults show.
export const commandCenterGetToolUI = createToolUIRegistry();

export const commandCenterGetAgentSuggestionsUI = createSuggestionsRegistry();

export const commandCenterGetAgentGreetingUI = createGreetingRegistry();
