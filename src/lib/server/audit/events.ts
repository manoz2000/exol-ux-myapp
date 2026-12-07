/* Copyright (c) 2024-present Wayvo Corp. */

// Actions are `area.object.verb` and permanent once shipped: to rename one, add a new event and mark the old
// one `deprecated: true`. `capture` lists only non-secret attribute codes. Define events with `defineAuditEvent`
// and targets with `defineAuditTarget` (`@wayvo-ai/core/common`).

export const APP_AUDIT_EVENTS = [] as const;

export const APP_AUDIT_TARGETS = [] as const;
