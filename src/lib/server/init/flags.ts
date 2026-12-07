/* Copyright (c) 2024-present Wayvo Corp. */

import type { FlagDefinition } from '@wayvo-ai/core/common';

/**
 * Every release flag this app declares — none yet. To add one:
 *
 *   import { defineFlag } from '@wayvo-ai/core/common';
 *   const newThing = defineFlag({ key: 'exol.new_thing', description: '…', owner: '…', removeBy: 'YYYY-MM-DD' });
 *   export const APP_FLAGS = [newThing] satisfies FlagDefinition[];
 *
 * Keep `satisfies`, never a `: FlagDefinition[]` annotation: `src/types/flags.d.ts` builds the app's
 * `FlagKey` union from this list's type, and an annotation widens every key to `string`, which
 * silently switches the key checking off. Removing a flag from here makes every leftover `flag:` /
 * `useFlag` / `isFlagEnabled` on its key a compile error. See `.cursor/rules/feature-flags.mdc`.
 */
export const APP_FLAGS = [] satisfies FlagDefinition[];
