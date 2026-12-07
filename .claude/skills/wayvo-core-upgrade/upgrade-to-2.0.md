# Part B — core 1.8.x → 2.0

2.0 replaces role checks in code with **code-defined permissions**. Code declares permissions and
requires them; roles are data, granted permissions in `wv_role_permissions` by migrations and, for an
app's own roles, by administrators on the roles page (`/admin/access/roles`). No role code is left in
TypeScript. Writing new permissions afterwards: `.cursor/rules/permissions-pattern.mdc`.

Full detail, when core is checked out next to the app:
`../core/docs/consumer-setup/permissions-upgrade.md` (every known difference is listed at its end)
and `../core/docs/consumer-setup/boot-upgrade.md`.

## B1. Install

- `pnpm add @wayvo-ai/core@<2.x>` then `pnpm install`: post-install copies `20261009_permissions.sql`,
  `20261009_remove_root.sql`, `20261011_core_read_only_role.sql`, `20261012_permission_grants*.sql`
  and the gated ones. Do this **before** the codemod and `grants:new`.
- `pnpm add -D tsx` if missing: the `wayvo` CLI loads `src/lib/common/permissions.ts` through it.
- The CLI is core's `wayvo` bin: `pnpm exec wayvo <command>` (optionally `"wayvo": "wayvo"` in
  scripts). Every command takes `--cwd`, `--app <id>` (default `appId` from config). It reads
  `DATABASE_URL` from the environment, then `.env`, then `.env.local`.

## B2. `pnpm exec wayvo authz-check`

Run it against a copy of the database. It reports role literals in `src/`, stored role lists
(Command Center audiences, flag targeting, workflow approvers, role-level profile values), grant
rows that are not valid, SCIM mappings to privileged roles, and whether a recoverable administrator
exists. Exits 1 on blocking findings. `--no-db` checks code only.

## B3. `pnpm exec wayvo codemod`, then `--write`

Read the dry run first. It converts:

| 1.8 | 2.0 |
|---|---|
| `roles: ['all_users', …]` (action, page, metric) | `requires: AUTHENTICATED` |
| page `roles: ['public']` | `requires: PUBLIC` |
| any other role set | a **bridge** permission `defineLegacyBridge([...])`, key `legacy.<sorted roles>.access` |
| `root` in a list | dropped (its holders become `admin`); `root` without `admin` is reported |
| DataSource `access: [{ ...DefaultFullAccess, roleCode }, …]` | `fullAccess(P)` / `readOnlyAccess(P)` / `accessSpec({ read, write, export?, audit? })` / `{ query, insert, … }` |

It writes `src/lib/common/legacy-permissions.ts` (`LEGACY_BRIDGES`), adds it to
`ServerConfig.permissions`, and writes `migrations/<date>_legacy_bridges.sql` granting each bridge to
exactly the roles that had it — so nobody gains or loses access on day one.

**It only reads `defineAction({ roles })`** — an app still on `ACTIONS` / `ACTION_ACCESS_ROLES` maps
must do Part A3 first. It never rewrites what it only reports (B4).

## B4. What the codemod reports but you fix by hand

| Found | Replace with | Found by |
|---|---|---|
| `session.user.roles.includes(…)`, helpers like `assertAnyRole` | `authorize(session, P)` / `requireAuthorized(session, P)` (`@wayvo-ai/core/server`) | **silent** (`User.roles` still exists, internal) — the role-boundary test (B10) |
| client `session.roles`, `useClientSession…()?.roles` | `usePermission(P)`, `useMissingPermission(P)` (`@wayvo-ai/core/hooks`) | **silent**: `UserSession.roles` is no longer sent, so it is `undefined` |
| `useHasRole`, `useCurrentUserRoles`, `getUserRoles`, `hasActionRole`, `loadUserRoles` | `usePermission` / `authorize(await auth(), P)` | compile error |
| `DefaultFullAccess`, `DefaultReadOnlyAccess` left in hand-built code | `fullAccess`, `readOnlyAccess`, `accessSpec` (`@wayvo-ai/core/ds`) | compile error |
| `SAVED_VIEW_ADMIN_ROLES`, `isSavedViewAdmin` | `canShareSavedViews`, `canChangeSavedView`, `isSavedViewOwner` (`/common`) | compile error |
| `CC_ADMIN_ROLES`, `CC_BASE_ROLES`, `hasCcAdminRole`, `MCP_USER_ROLE`, `MCP_ADMIN_ROLE`, `PRIVILEGED_ROLES` | a permission (`CORE_PERMISSIONS.<resource>.<action>` for core's) | compile error |
| `enableDevtoolsForRoles` | `enableDevtoolsFor(session.permissions, P?)` | compile error |
| sidebar `isHidden(roles)` | `hiddenWhen(session)` with `authorize` | boot error |
| Command Center agent `roles: [...]` (not converted) | `requires: P` or `AUTHENTICATED` | compile error |
| `assignRolesToUser`, `endDateRolesToUser`, `bulkAssignRolesToUsers`, `syncUserRoles`, `endDateUser`, `reactivateUser` with `createdBy`/`updatedBy` | `actor: { kind: 'human', userName }` (or `{ kind: 'service', id }`) | compile error |
| raw SQL writing `wv_user_roles` / `wv_roles` / `wv_role_permissions` | the `user.ts` helpers above (they lock, check, audit and bump) | role-boundary test; review |
| a session built by hand (`{ user: { roles: [...] } }`), or the removed `BACKGROUND_JOB_SESSION` (`BACKGROUND_JOB_USER_NAME` for its name), in a job or script | system job: `JobEntry.permissions` and `currentJobSession()`; trusted code outside a job: `makeServiceSession(...)`; work done for a user: `makeBackgroundJobSession(client, { userName, jobId })` (`@wayvo-ai/core/server`) | **silent**: it has no loaded access, so every check refuses |
| role lists stored as data (flag targeting, CC audiences, approvers) naming `user` / `all_users` | real role codes; these no longer mean "everyone" | `authz-check` |

**Check the app's roles:** `SELECT role_code, app_id FROM wv_roles`. `wv_roles.app_id` defaults to
`'core'`, so a role a 1.x app migration inserted without stating `app_id` is a **core role** in 2.0:
effective in every app on the database and read-only on the roles page. Granting it the app's own
keys still works (the grant is under the app's id). Declare it in the app's `defineRoles` like the
others; `grants:new` writes `INSERT … ON CONFLICT (role_code) DO NOTHING`, so the existing row is
kept. New app roles always state `app_id`.

## B5. `src/lib/common/permissions.ts`

One browser-safe file (imports only `@wayvo-ai/core/common`):

```ts
import { CORE_ROLES, definePermissions, defineRoles } from '@wayvo-ai/core/common';

export const APP_ROLES = defineRoles({
  roles: {
    buyer: { name: 'Buyer', description: 'Raises and tracks purchase requests.' },
  },
});

export const APP_PERMISSIONS = definePermissions({
  area: 'acme', // camelCase, the app's own; never 'core' or 'legacy'
  title: 'Vendor Management',
  // Optional: the core role core_read_only (every core view) also sees this app's pages.
  defaultRolesByAction: { view: [CORE_ROLES.core_read_only] },
  categories: {
    vendors: {
      title: 'Vendors',
      resources: {
        // A resource with a page has view, export and manage (explicit form: the shorthand's
        // manage implies only view).
        vendors: {
          title: 'Vendors',
          permissions: {
            view: { title: 'View vendors', description: 'Open the vendors page and see every vendor.', defaultRoles: [APP_ROLES.buyer, CORE_ROLES.admin] },
            export: { title: 'Export vendors', description: 'Download the vendor list.', implies: ['vendors.view'], defaultRoles: [CORE_ROLES.admin] },
            manage: { title: 'Manage vendors', description: 'Create, change and deactivate vendors.', implies: ['vendors.export'], defaultRoles: [CORE_ROLES.admin] },
          },
        },
      },
    },
  },
});
```

```ts
// ServerConfig
permissions: [APP_PERMISSIONS, LEGACY_BRIDGES],
```

- Use them at call sites: `requires: APP_PERMISSIONS.vendors.view` (sidebar entries and detail
  pages), DataSource `access: accessSpec({ read: APP_PERMISSIONS.vendors.view, write:
  APP_PERMISSIONS.vendors.manage, export: APP_PERMISSIONS.vendors.export })`, actions `view` to read
  and `manage` to change.
- `AUTHENTICATED` only for what every signed-in user should reach. `PUBLIC` only on exempt pages.
- Bridges keep 1.x behaviour; replace them one at a time later (define the permission, grant it to
  the bridge's roles in a new migration, switch call sites, drop the bridge).
- Boot fails, listing every problem, on a bad tree (duplicate key, `implies` cycle, reserved area,
  a role that is not declared).

## B6. `pnpm exec wayvo grants:new`, then `--write`

No database needed. It prints, then writes as one new migration, the `INSERT INTO wv_roles` for
each declared app role no migration creates yet and the grants from `defaultRoles` no migration
writes yet (gated roles get a second file with the same `-- requires-feature:`). It only adds; an
administrator's later change is never undone. It refuses (exit 1, `file:line`) a grant statement it
cannot read. Never edit the file afterwards — change the tree and run it again.

## B7. Admin pages moved — no redirects

`git mv` each wrapper folder the app has under `src/app/(secure)/admin/` (contents unchanged — they
import core's pages by name). A wrapper left at an old path is an undeclared route and is refused.
Then `git grep -E "/admin/(config|monitoring|audit-log)"` for links.

| 1.x | 2.0 |
|---|---|
| `config/users`, `config/roles`, `config/user-roles`, `config/scim`, `monitoring/sessions` | `access/users`, `access/roles`, `access/user-roles`, `access/scim`, `access/sessions` |
| `config/{apps,themes,lookups,profile-options,flags,short-urls}` | `settings/{…same}` |
| `config/oauth-clients`, `config/mcp` | `integrations/oauth-clients`, `integrations/mcp` |
| `audit-log` | `activity/audit-log` |
| `monitoring/audit`, `monitoring/domain-audit`, `monitoring/activity` | `activity/field-changes`, `activity/command-center-audit`, `activity/monitor` |
| `monitoring/user-activity`, `monitoring/user-activity-history` | `activity/user-activity`, `activity/user-activity-history` |
| `monitoring/{health,jobs,email-requests,cache,db-logs,memory-samples}` | `operations/{…same}` |
| `monitoring/api-playground`, `monitoring/sql-browser` | `developer/api-playground`, `developer/sql-browser` |

The Code Generator was removed: delete the app's `config/gen` folder and `templateCodeGenFunctions` in `server-config.ts`.

An app's own copy of a core sidebar module states core's permission on each entry
(`requires: CORE_PERMISSIONS.mcpServers.manage`).

## B8. Boot writes nothing

- A database error loading flag, profile option or MCP decisions now **fails startup** (a missing
  table only warns).
- Removed: `FeatureFlagsDS`, `ProfileOptionsDS`, `McpGroupsDS`, `McpTargetsDS`, `McpExposuresDS`,
  `getProfileOptionChoices`, `syncMetrics`, `MetricDetail.lastSyncedAt`.
- Metric embeddings come from the `metricsEmbeddingRefresh` job, which runs only on a worker: one
  replica needs `WAYVO_SERVER_MODES` including `worker` (or, with that unset, `RUN_SCHEDULER=true`).
  In dev, start with `WAYVO_SERVER_MODES=web,api,worker` and run it from `/admin/operations/jobs`.

## B9. Behaviour the UI and clients must expect

- **Refusals are HTTP 403** `{ status: 'ERROR', message, retryable: false, code:
  'PERMISSION_REQUIRED', permission }` (was a `UserError` with 200). Client code that only checked
  `status` keeps working; code that branched on `res.ok` sees an error now.
- **Controls the user may not use stay visible, disabled, with the reason** — never hidden by
  permission: `useMissingPermission(P)` returns the reason (or `undefined`);
  `PageLayoutTemplate` takes `addButtonDisabledReason`, `editReadOnlyReason`,
  `exportDisabledReason`; `TableAction` takes `disabledReason`.
- **Export needs `export`.** `/api/export-ds` checks the DataSource's `export` requirement (1.x
  checked `query`); a DataSource without one cannot be exported.
- **Page access is segment-aware**, the most specific declared route decides, and an undeclared
  path is refused (declare detail pages with `hidden: true`).
- **Role changes apply on the next request** (no sign-out needed).

## B10. Tests

```ts
// src/test/role-boundary.test.ts — fails, listing each file, when app code reads role codes
import { describe, it } from 'vitest';
import { checkRoleBoundary } from '@wayvo-ai/core/overrides-check';

describe('role data', () => {
  it('is read only through permissions', () => {
    checkRoleBoundary({ root: process.cwd() }); // allow: { 'path/file.ts': 'reason' } for exceptions
  });
});
```

- Tests that built sessions with `roles` now get refusals: mock `authorize` from
  `@wayvo-ai/core/server`, or give the test session the permissions it needs.
- Keep the strict-inputs test (Part A4) and add the import-boundaries test if the app lacks one.

## Shared databases (several apps, one database)

Apps can move to 2.x one at a time. Core's 2.0 migrations are additive and run once, from the
first 2.x app to boot. 1.x apps keep working: `root`'s holders become `admin`, and every 1.x role
list naming `root` also names `admin`. Until **every** app on the database runs 2.x:

1. **Assign roles only from a 2.x app.** A 1.x app assigns core roles under 1.x rules (a 1.x
   `user_admin` can make someone `admin`, which in 2.x administers every app).
2. A role change made in a 1.x app reaches 2.x apps at that user's next sign-in, not immediately.
3. 1.x apps ignore grants: `core_read_only`, new app roles and roles-page changes affect 2.x apps only.
4. **The first 2.x boot is one-way** (it removes `root`). Back up and rehearse on a copy first.
5. **Name the generated migrations after the app.** The apps share one `wv_migrations` table keyed by
   file name, and every app gets the same default (`<date>_legacy_bridges.sql`,
   `<date>_permission_grants.sql`), so the second app's would fail boot with a checksum mismatch.
   Pass `--name <appId>_legacy_bridges` to `codemod` and `--name <appId>_permission_grants` to
   `grants:new` (an `appId` with `-` becomes `_`).

Lost every administrator? `pnpm exec wayvo grant-admin <user> [--unlock]`.
