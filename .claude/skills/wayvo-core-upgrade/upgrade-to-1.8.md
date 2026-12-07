# Part A — core 1.7.x → 1.8.22

Each section says the version that brought the change, what breaks, and how you find out. "Silent"
means nothing fails: you have to look. Order follows the steps in [SKILL.md](SKILL.md).

## A1. Dependencies and install

- Set `@wayvo-ai/core` to the target version. Match core's pins for every package the app also
  lists. From 1.7.3 to 1.8.22: `next` 16.3.5 → **16.3.8**, `lucide-react` 1.46.0 → **1.49.0**,
  `vitest` / `@vitest/browser-playwright` / `@vitest/coverage-v8` 5.0.0 → **5.0.3**, `pg` →
  8.23.1, and the `better-auth` peer is **gone** (remove it unless the app imports it itself).
  React 19.3.0, zod 4.6.5, `ai` 7.0.99, TypeScript 7.0.2 and TanStack Table 9.2.4 are unchanged.
  `engines.node` is `>=24.18.1` (some apps still declare `>=24.13.0`).
- `pnpm sync-deps:fix`, run **in core**, aligns every app at once (versions, `pnpm-workspace.yaml`
  overrides and catalog, `packageManager`) on whatever branch each has checked out, then runs
  `pnpm install` in each. It re-dumps `pnpm-workspace.yaml`, dropping comments. For one app, copy
  the pins by hand.
- `pnpm install`. The app's `scripts/post-install.js` copies core's new `migrations/*.sql` into
  `migrations/`, **skipping files that already exist**.
- **`20260921_mcp.sql` was edited in place** between 1.7.4 and 1.8.8. If the app's copy is older,
  delete it and `pnpm install` again to get the final one. If a database already ran an older copy
  (only when MCP was enabled there), boot fails with `Checksum mismatch for migration
  20260921_mcp.sql`; the file's header has the reset recipe.

## A2. Action codegen is gone (1.7.4)

The `wayvo-codegen-action-params` bin and the `./codegen` export were removed. Delete the
`codegen:action-params` script, `param-schemas.generated.ts`, any pre-commit or post-install step
that ran it, and the app's own `src/app/api/action/route.ts` / `invoke.ts` implementations (A3
replaces them). Found by: `pnpm install` / the script failing.

## A3. Server actions: one `defineAction` per action (1.7.4)

**Before (1.7.x):**

```ts
// src/lib/server/actions/index.ts
import { coreActions } from '@wayvo-ai/core/server';
export const ACTIONS = { ...VENDORS_ACTIONS, ...coreActions.ACTIONS };
export const ACTION_ACCESS_ROLES: Record<ActionName, string[]> = {
  ...VENDORS_ACTION_ACCESS_ROLES, ...coreActions.ACTION_ACCESS_ROLES,
};
// + ServerConfig.actionRegistry: { ACTIONS, ACTION_ACCESS_ROLES, WORKFLOW_CALLABLE_ACTIONS, ... }
```

**After:**

```ts
// src/lib/server/actions/vendors.ts — one list per module
import { z } from 'zod';
import { defineAction } from '@wayvo-ai/core/server';
export const VENDORS_ACTIONS = [
  defineAction({ name: 'getAllVendors', roles: ['all_users'], input: z.tuple([]), handler: getAllVendors }),
  defineAction({
    name: 'approveVendor',
    roles: ['admin', 'buyer-admin'],
    input: z.strictObject({ vendorId: z.string() }),
    handler: (client, session, { vendorId }) => approveVendor(client, session, vendorId),
  }),
] as const;

// src/lib/server/actions/index.ts — the app's actions only, never core's
export const APP_ACTIONS = [...VENDORS_ACTIONS, ...DOCUMENTS_ACTIONS] as const;
export type { ActionName, ActionOutput, ActionParams } from '@wayvo-ai/core/common';
```

`roles` is the 1.8 field, copied unchanged from the old `ACTION_ACCESS_ROLES` entry; Part B's
codemod turns it into `requires`. **The codemod reads `defineAction({ roles })`, not
`ACTION_ACCESS_ROLES` maps**, so convert the maps first.

Wiring (each once per app):

```ts
// src/lib/server/init/server-config.ts
const serverConfig: ServerConfig = { /* ... */ actions: APP_ACTIONS }; // required; [] if none

// src/types/actions.d.ts
import type { APP_ACTIONS } from '@/lib/server/actions';
declare module '@wayvo-ai/core/common' {
  interface ActionTypeRegistry {
    actions: typeof APP_ACTIONS;
  }
}

// src/app/api/action/route.ts
import { actionRoute } from '@wayvo-ai/core/server/routes';
const { POST } = actionRoute;
export { POST };
export const runtime = 'nodejs';
```

- `defineAction` never lives in a `'use server'` module.
- Tuple `input` → positional handler params `(client, session, a, b)`; object `input` → one
  named-params object `(client, session, input)`.
- Optional fields: `output`, `description`, `secretParams`, `rateLimit`, `workflowCallable` (was
  `WORKFLOW_CALLABLE_ACTIONS`), `feature`, `mcp`, `overrides`.
- A name equal to a core action is a boot error. To replace a core action on purpose, set
  `overrides: true` and reach the original with `getCoreActionHandler(name)`.
- Clients keep calling `useQuery('name', …)` / `useMutation`; names, params and outputs are now
  typed from `APP_ACTIONS`.
- Params are now parsed by the schema: defaults and transforms apply, trailing `undefined` arguments
  are dropped, an `undefined` in the middle arrives as `null`. `invokePublicAction` and the `public`
  action role are gone.
- **Converting many actions at once:** the one-time converter core used for every app in 1.7.4 is in
  core's history. From a worktree of core at `cd7c7939`: `pnpm tsx scripts/migrate-actions.ts
  <appRoot> --dry-run`, read its report, then without `--dry-run` on a clean tree. It writes
  `defineAction({ roles })` lists, `index.ts`, `src/types/actions.d.ts` and `actions: APP_ACTIONS`,
  and exits 1 listing what it left for a human (`'use server'` modules, computed role maps, core
  action overrides). Delete the `actions: paramValidation: report` block it appends to
  `config/default.yml` (A4). An app with a `core-1.8` branch does not need it.
- Found by: `pnpm typecheck` (no `actionRegistry` on `ServerConfig`, no `coreActions`).

## A4. Strict action inputs (1.8.1)

Every object schema anywhere inside `input` must be `z.strictObject`. `z.object`, `z.looseObject`,
`.passthrough()`, `.catchall(x)` and `.catch()` **fail boot**, listing every `action → path`. A call
with an undeclared key throws a `UserError`: declare the key (`.optional()`) rather than loosening.
Delete `actions: { paramValidation: … }` from `config/*.yml` and any
`WAYVO_ACTION_PARAM_VALIDATION`. Pin it:

```ts
// src/lib/server/actions/__tests__/strict-inputs.test.ts
import { findNonStrictActionInputs } from '@wayvo-ai/core/common';
import { describe, expect, it, vi } from 'vitest';
import { APP_ACTIONS } from '@/lib/server/actions';

// The server barrel does not load under Vitest's node environment; defineAction must return its
// argument so the real schemas are walked. Stub anything else an action module uses at import time.
vi.mock('@wayvo-ai/core/server', () => ({ defineAction: (definition: unknown) => definition }));

describe('APP_ACTIONS', () => {
  it('declares only strict object inputs', () => {
    expect(findNonStrictActionInputs(APP_ACTIONS)).toEqual([]);
  });
});
```

## A5. Import barrels (1.8.0, 1.8.3)

Removed: `@wayvo-ai/core/ui`, `@wayvo-ai/core/pages`, `@wayvo-ai/core/codegen`, and the deep
`@wayvo-ai/core/components/{ui,chat,elements}/*` exports. Found by: `pnpm typecheck`.

Every name moved to one narrow barrel: `@wayvo-ai/core/ui/<name>` with `<name>` one of `admin`,
`auth`, `chat`, `codegen`, `command-center`, `components`, `editor`, `feedback`, `flow`,
`navigation`, `notifications`, `page-layout`, `pivot`, `profile`, `providers`, `smart-search`,
`workflows` — or a non-UI barrel (`/hooks`, `/server`, `/auth`, `/common`). Typical homes:

| Name kind | Barrel |
|---|---|
| `PageShell`, `PageLayoutTemplate`, fields, table cells, `Popup`, table types | `/ui/components` |
| Store hooks (`useDBRows`, `useCurrentRowSync`, `useRowValue`, …) | `/hooks` |
| `showError`, `showSuccess`, toasts | `/ui/notifications` |
| Admin pages (`UsersPage`, `ScimPage`, `OAuthClientsPage`, `McpAdminPage`, …) | `/ui/admin` |
| `AppProvider` and other providers | `/ui/providers` |
| Sidebar and navigation, `SidebarActionMap` | `/ui/navigation` |
| Login and SSO pages | `/ui/auth` |

For any other name, find its barrel:
`grep -l "\bName\b" node_modules/@wayvo-ai/core/dist/wayvo-exports/core/ui/*/index.d.ts node_modules/@wayvo-ai/core/dist/wayvo-exports/core/*/index.d.ts`.

- `declare module '@wayvo-ai/core/ui'` now augments nothing, silently. Session types augment
  `@wayvo-ai/core/common` (`UserSession`, `SessionMetadata`, `UserSettings`); `SidebarActionMap`
  augments `@wayvo-ai/core/ui/navigation`.
- TanStack table types come from `@wayvo-ai/core/ui/components`, never `@tanstack/react-table`.
- Core's `auth.ts`, `user.ts` and the SAML module became `server-only` in 1.7.5: a client component
  that imported `signOut`, `auth` or a password action from `@wayvo-ai/core/auth` as a server action
  fails the build. Use `useMutation('signOut')`, or the `@wayvo-ai/core/server/actions/login` and
  `/server/actions/password-reset` entry points.
- Consider an `import-boundaries` test that bans `@wayvo-ai/core/ui'`, `/pages` and `'use server'`
  action lists (copy one from an app that has it, e.g. `demo`).

## A6. One tsconfig; shadcn components live in core

Keep a single `tsconfig.json` (delete `tsconfig.{base,prod,local}.json` and any script that checks
them). Its `paths` map shadcn components to core's copy, with no fallback to the app:

```json
"@/components/ui/*": ["./node_modules/@wayvo-ai/core/dist/components/ui/*"],
"@/components/chat/*": ["./node_modules/@wayvo-ai/core/dist/components/chat/*"],
"@/components/elements/*": ["./node_modules/@wayvo-ai/core/dist/components/elements/*"],
"@/*": ["./src/*"]
```

A file in the app's `src/components/ui/` is never loaded; a missing shadcn component is added in
core.

## A7. Transactions and migrations (1.8.15)

- **Transactions.** Begin, commit and roll back with `beginTransaction` / `commitTransaction` /
  `rollbackTransaction` (`@wayvo-ai/core/server`), never `client.query('BEGIN')`. A raw `BEGIN` is
  untracked: posting to an audited DataSource (Users, UserRoles, Roles, Apps, ProfileOptionValues,
  McpServers, WorkflowApiKeys, WorkflowIntegrations, …) or recording an audit event in it throws
  `… must run inside a transaction (use transaction() or a withDB* wrapper)`. Found by: runtime only —
  `git grep -nE "query\\(['\"](BEGIN|COMMIT|ROLLBACK)"` and convert each.
- **`signOutAllUserSessions(client, userName, { reason, actor })`** takes a required third argument
  (`SESSION_REVOKE_REASON`, an audit actor). Found by: `pnpm typecheck`.
- **`scripts/migrate.ts`** calls `runMigrationsLocked` (`@wayvo-ai/core/cli`) instead of
  `runMigrations`: one transaction under the migration advisory lock, the same as startup:
  ```ts
  import { runMigrationsLocked } from '@wayvo-ai/core/cli';
  await runMigrationsLocked(client, console as any);
  ```
  Consequences: no `CREATE INDEX CONCURRENTLY` in a migration; startup now **waits** for the lock
  instead of serving on the old schema.
- **Workflow "call action" steps** run the action inside a transaction (1.8.20): a throw rolls back
  its earlier writes; an action with its own raw `BEGIN`/`COMMIT` ends the outer one early. Silent.

## A8. Audit log (1.8.15)

`20260929_audit_events.sql` (copied by install) creates the append-only `wv_audit_events`. Core
writes its events from the first start, but **reads are refused until** the app sets:

```ts
// ServerConfig
audit: { tenancy: 'single' }, // or 'multi' with resolveTenant
```

- Add the page wrapper. Going straight to 2.0, put it at its 2.0 path:
  ```tsx
  // src/app/(secure)/admin/activity/audit-log/page.tsx   (1.8.x: admin/audit-log/page.tsx)
  import { AuditLogPage } from '@wayvo-ai/core/ui/admin';
  export default function Page() {
    return <AuditLogPage />;
  }
  ```
- A dedicated pool of `db.auditPoolMax` connections (default 3, `PG_AUDIT_POOL_MAX`) per replica:
  check the database's connection limit.
- `/api/export-ds` records the export first; if that write fails (the DB role lacks INSERT on
  `wv_audit_events`) the export returns 500.
- **Tests must never write `wv_audit_events`** (it is append-only): mock
  `@wayvo-ai/core/server`'s `recordAuditEvent` family or use a throwaway schema.
- Recording the app's own events (`defineAuditEvent`, `recordAuditEvent`, a DataSource `audit`
  block) is optional; see `../core/docs/consumer-setup/audit-log.md`.

## A9. Routes

- **Magic link (1.8.18).** Replace the app's own magic-link route code with core's:
  ```ts
  // src/app/api/auth/magic-link/login/[token]/route.ts
  import { magicLinkLoginRoute } from '@wayvo-ai/core/auth';
  export const { GET } = magicLinkLoginRoute;
  export const runtime = 'nodejs';

  // src/app/api/auth/magic-link/master/[token]/route.ts
  import { createMagicLinkMasterRoute, magicLinkMasterRoute } from '@wayvo-ai/core/auth';
  export const { GET } = magicLinkMasterRoute; // or createMagicLinkMasterRoute({ delivery: 'redirect' })
  export const runtime = 'nodejs';
  ```
  New config `rateLimits.magicLinkLogin` (default 10 per recipient per hour).
- **Forced password change (1.8.19).** A session whose user must change their password gets HTTP
  403 `{ status: 'ERROR', code: 'PASSWORD_CHANGE_REQUIRED', … }` from every API except a short
  allow-list. Core's wrappers and the proxy enforce it. The app must add it where it resolves the
  session itself:
  ```ts
  // any route.ts that calls auth() directly
  const session = await auth();
  const refused = refuseRouteDuringPasswordChange(session, req.nextUrl.pathname); // @wayvo-ai/core/server
  if (refused) return refused;
  ```
  A `'use server'` function that calls `auth()` directly calls `assertNoPendingPasswordChange(session,
  { resourceType, resource })`. A custom forced-change page may load only allow-listed resources.
  Found by: nothing — `git grep -l "await auth()" src/app` and check each.
- **MCP (only if the app enables `features.mcp`):** the endpoint moved from `/api/mcp` to `/mcp`
  (1.8.4), with no alias. Move the file to `src/app/mcp/[[...group]]/route.ts` (re-export `mcpRoute`
  from `@wayvo-ai/core/server/routes`); clients reconnect. Ship `public/logo-mini.png` (90×90) for
  connector cards.
- **OAuth (only if the app used MCP OAuth before 1.8.8):** the hand-built server was replaced. Delete
  `api/oauth/{register,token,revoke}`, `oauth/authorize/page.tsx` and `api/oauth-consent/decision`;
  add `api/oauth2/[...path]` (`oauth2Route`), `.well-known/openid-configuration`, and
  `oauth/consent/[uid]/page.tsx` (`OAuthConsentPage`). Config `features.mcp.oauth` and `mcp.oauth.*`
  now **fail boot** — use the top-level `oauth:` block. Add `'oidc-provider'` to
  `serverExternalPackages`. Details: `../core/docs/consumer-setup/oauth.md`.
- **Flow apps (1.8.22):** add `flow/boards/page.tsx` rendering `FlowBoardsPage` (`/ui/flow`), or
  core's Flow sidebar links to a 404.
- SCIM, external MCP servers and Azure storage are opt-in and unchanged for apps that do not use
  them; their setup is in `../core/docs/consumer-setup/`.

## A10. Silent behaviour changes to retest

| Version | Change | Retest |
|---|---|---|
| 1.7.4 | `UserSessions` DataSource shows a non-admin only their own sessions; `csrfToken` is never returned | session monitors |
| 1.8.4 | `safeReturnPath`: an absolute or off-origin return URL after sign-in goes to `/` | sign-in redirects |
| 1.8.8 | `auth()` with any `Authorization: Bearer` header uses only the bearer, never the cookie; an empty bearer is signed out | API clients sending both |
| 1.8.13 | `createCCChatRoute` filters custom tools by the domain's `tool_ids`; a custom tool name starting `mcp_` throws | Command Center custom tools |
| 1.8.15 | Model picker ids renamed (`claude-sonnet-5` → `claude-sonnet-5-5`, `gpt-5.6-*` → `gpt-6-*`); removed `*_ECONOMICS` constants; an unknown id is a `UserError` | stored model choices, Bedrock access |
| 1.8.15 | `/api/export-ds` writes dates as ISO-8601 UTC with time (was `yyyy-MM-dd` in server time) | downstream CSV/XLSX consumers |
| 1.8.15 | Stricter query validation: `aggregate` entries, `treeOptions`, `parentRow.level` required, tree queries Postgres-only | tree pages, custom aggregates |
| 1.8.15 | A newer main query aborts the in-flight one | pages that fire overlapping queries |
| 1.8.19 | The table is `inert` and pagination disabled while the store loads or saves | e2e tests that click a busy table |
| 1.8.19 | Saved views: only the owner changes a view; sharing needs admin / app_admin (2.0: `core.savedViews.share`) | saved views |
| 1.8.19 | An `APP_ID` attribute is never written on UPDATE; `beforeDelete` gets `previousRows` (the database rows) — authorize from those, not posted rows | DataSource hooks |
| 1.8.19 | Dates render in the `core.timezone` profile option's zone when set; page, sorting, column and saved-view state persist across navigation | date columns, page state |
