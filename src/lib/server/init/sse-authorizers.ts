/* Copyright (c) 2024-present Wayvo Corp. */

import { registerAppSSEAuthorizers as registerCoreSSEAuthorizers } from '@wayvo-ai/core/server';

/**
 * Custom SSE channel authorizers, registered at server init: the SSE stream route refuses a `custom:` channel no
 * authorizer accepts. Core registers its own channels; this app adds none.
 */
export function registerAppSSEAuthorizers(): void {
  registerCoreSSEAuthorizers();
}
