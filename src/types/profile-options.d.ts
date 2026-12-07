/* Copyright (c) 2024-present Wayvo Corp. */

import type { APP_PROFILE_OPTIONS } from '@/lib/server/init/profile-options';

// Typed profile-option keys and values. With this augmentation, core's `ProfileOptionKey` and the
// value type each read returns are exactly what `APP_PROFILE_OPTIONS` declares, plus core's own
// options. Nothing to maintain here: add or remove a `defineProfileOption` in
// `lib/server/init/profile-options.ts` and the types follow. Needs @wayvo-ai/core >= 1.6.55.
declare module '@wayvo-ai/core/common' {
  interface ProfileOptionRegistry {
    options: typeof APP_PROFILE_OPTIONS;
  }
}
