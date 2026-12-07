/* Copyright (c) 2024-present Wayvo Corp. */

import type { ProfileOptionDefinition } from '@wayvo-ai/core/common';

/**
 * Every profile option this app declares — none yet. To add one:
 *
 *   import { defineProfileOption, type ProfileOptionDefinition } from '@wayvo-ai/core/common';
 *   const maxRows = defineProfileOption({
 *     key: 'exol.export_max_rows',
 *     description: 'Most rows a single export may contain.',
 *     type: 'number',
 *     default: 1000,
 *     levels: ['app', 'role'],
 *   });
 *   export const APP_PROFILE_OPTIONS = [maxRows] satisfies ProfileOptionDefinition[];
 *
 * Keep `satisfies`, never a `: ProfileOptionDefinition[]` annotation: `src/types/profile-options.d.ts`
 * builds the app's `ProfileOptionKey` union and each option's value type from this list's type, and
 * an annotation widens every key to `string`, which silently switches the key checking off. Removing
 * an option from here makes every leftover read of its key a compile error. Keys must not start with
 * `core.`. The empty array is deliberate: passing `profileOptions` on `ServerConfig` is what makes
 * the admin sidebar link appear. See `.cursor/rules/profile-options.mdc`.
 */
export const APP_PROFILE_OPTIONS = [] satisfies ProfileOptionDefinition[];
