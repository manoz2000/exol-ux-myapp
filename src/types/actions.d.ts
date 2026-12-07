/* Copyright (c) 2024-present Wayvo Corp. */

import type { APP_ACTIONS } from '@/lib/server/actions';

// Typed server actions. With this augmentation, core's `ActionName` / `ActionParams` / `ActionOutput` —
// what `useQuery`, `useMutation` and friends accept — cover core's actions plus every action in
// `APP_ACTIONS`. Nothing to maintain here: add a `defineAction` to a module list and the types follow.
declare module '@wayvo-ai/core/common' {
  interface ActionTypeRegistry {
    actions: typeof APP_ACTIONS;
  }
}
