/* Copyright (c) 2024-present Wayvo Corp. */

import type { APP_FLAGS } from '@/lib/server/init/flags';

// Typed release-flag keys. With this augmentation, core's `FlagKey` — what `isFlagEnabled`,
// `useFlag`, `<Flag flag>` and `ServerPageItem.flag` accept — is exactly the keys in `APP_FLAGS`
// plus core's own flags. Nothing to maintain here: add or remove a `defineFlag` in
// `lib/server/init/flags.ts` and the union follows. Needs @wayvo-ai/core >= 1.6.54; on an older
// core the interface is simply unused.
declare module '@wayvo-ai/core/common' {
  interface FlagKeyRegistry {
    keys: (typeof APP_FLAGS)[number]['key'];
  }
}
