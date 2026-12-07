---
name: wayvo-core-upgrade
description: Upgrade a Wayvo app's @wayvo-ai/core from 1.7.x or 1.8.x to 2.0 — defineAction instead of ACTIONS / ACTION_ACCESS_ROLES maps, the removed /ui and /pages barrels, strict action inputs, audit log, transaction helpers, locked migrations, magic-link and password-change gates, MCP/OAuth route moves, then the 2.0 permission model (codemod, permissions.ts, grants:new, moved admin pages, boot changes). Use when bumping @wayvo-ai/core across these versions, when an app fails to compile or boot after a core bump, or when converting role checks to permissions.
---

> **App-specific overrides:** this skill is synced from `@wayvo-ai/core` — do not edit it in an
> app. This repo's own conventions live in `.cursor/rules/project.mdc`, which wins on conflict.

# Upgrading an app to @wayvo-ai/core 2.0

Two halves, always in this order, one commit (or more) per step so a failure is easy to bisect:

- **Part A — up to 1.8.22.** Mostly mechanical, mostly caught by the compiler and by boot.
  Reference: [upgrade-to-1.8.md](upgrade-to-1.8.md).
- **Part B — 2.0.** Permissions replace roles in code, the admin pages move, boot writes nothing.
  Reference: [upgrade-to-2.0.md](upgrade-to-2.0.md).

This skill is enough to do the upgrade. For more detail, when core is checked out next to the app,
read `../core/docs/consumer-setup/` (`permissions-upgrade.md`, `boot-upgrade.md`, `audit-log.md`,
`migrations.md`, `mcp.md`, `oauth.md`, `scim.md`, `cc-mcp-servers.md`); they are not in the npm package.

## 0. Before touching code

1. **Where is the app now?** `git status`, `git branch -a`, and
   `node -p "require('./package.json').dependencies['@wayvo-ai/core']"`.
   - **Usually core 2.0 is already installed by the workspace rollout** (below), on either
     `core-1.8` rebased on `main` (a `core-1.8` branch on 1.8.18 already did most of Part A:
     actions, barrels, strict inputs, tsconfig, magic-link, audit) or `main` (1.8 work already
     merged). `package.json` says 2.0, core's 2.0 migrations are copied, the rules and this skill
     are synced, and the code is still 1.x-shaped, so `pnpm typecheck` is red. That is the starting
     point, not something to back out of.
   - Otherwise (an app upgraded on its own): bump core yourself (A1).
   - Either way, check each step's "done when" rather than assuming it is done, and do only what
     is missing. An app on 1.7.x code with no `core-1.8` branch needs all of Part A.
2. **Branch.** Stay on `core-1.8` when that is what is checked out. On `main`, create `core-2.0` from
   it before the first commit. Never commit the upgrade on `main`.
3. **Shared database?** Apps on one database can upgrade one at a time, but read "Shared
   databases" in [upgrade-to-2.0.md](upgrade-to-2.0.md) before the first ships: the first 2.x app
   to boot rewrites `root` for every app on it. Back up the database and rehearse on a copy.
4. **Testing an unpublished core:** in core `pnpm build && pnpm pack`, then
   `pnpm add ../core/wayvo-ai-core-<version>.tgz` here. Restore `pnpm add @wayvo-ai/core@<version>`
   before committing — the pre-commit hook requires an exact published version. Never `pnpm link`.
5. Commands are `pnpm` only. Never `npx tsc`; use `pnpm typecheck`.

### The workspace rollout (how core 2.0 reaches every app at once)

When core is published for all apps together:

1. In every consuming repo: pull `main`; if a `core-1.8` branch exists and is not merged, rebase it
   on `main` and leave it checked out; otherwise stay on `main`. (`pnpm sync` acts on whatever
   branch each repo has checked out.)
2. In core: `pnpm go` (publishes the version in core's `package.json`; it does not sync).
3. In core: `pnpm sync` — `sync-deps:fix` (sets `@wayvo-ai/core` and every shared dependency to
   core's pins, aligns `pnpm-workspace.yaml`, runs `pnpm install` in each app, which copies core's
   migrations), then `sync-skills:update`, then `sync-rules:write` (copies the rules and this skill).
4. Then, per app, this skill from step 0. The sync commits nothing: review the diff it left in each
   repo and commit it as the first upgrade commit.

## Part A — to 1.8.22

| # | Step | Done when |
|---|---|---|
| A1 | Bump core and align dependencies (`next` 16.3.8, `lucide-react` 1.49.0, `vitest` 5.0.3, drop `better-auth`); `pnpm install`. Already done by the workspace rollout's `pnpm sync` — then only drop `better-auth` if unused | `pnpm install` clean; new `migrations/*.sql` copied |
| A2 | Remove action codegen (`codegen:action-params` script, `param-schemas.generated.ts`, its pre-commit step) | no reference to `codegen` or `wayvo-codegen-action-params` |
| A3 | Actions: `ACTIONS` + `ACTION_ACCESS_ROLES` maps → `defineAction` lists, `APP_ACTIONS`, `ServerConfig.actions`, `src/types/actions.d.ts`, `actionRoute` re-export | no `ACTION_ACCESS_ROLES`, no `actionRegistry`, no hand-written `ActionParams` |
| A4 | Strict inputs: every object in an action `input` is `z.strictObject`; drop `actions.paramValidation`; add the strict-inputs test | boot has no strict-input error; test passes |
| A5 | Imports: `@wayvo-ai/core/ui`, `/pages`, `/components/*` → narrow barrels; fix `declare module` targets | `git grep -E "@wayvo-ai/core/(ui|pages|components)['/]"` finds only `/ui/<name>` |
| A6 | One `tsconfig.json` with core's `@/components/ui/*` mapping | `pnpm typecheck` passes |
| A7 | Transactions and migrations: `beginTransaction` helpers instead of raw `BEGIN`; `signOutAllUserSessions(..., { reason, actor })`; `runMigrationsLocked` in `scripts/migrate.ts` | no raw `client.query('BEGIN')` |
| A8 | Audit log: `ServerConfig.audit`, the Audit Log page wrapper, `db.auditPoolMax` headroom | the Audit Log page loads |
| A9 | Routes: magic-link re-exports; `refuseRouteDuringPasswordChange` in every `route.ts` that calls `auth()`; MCP at `/mcp`, OAuth on `/api/oauth2` (only if used); Flow boards page (Flow apps) | each listed route answers |
| A10 | Read the silent behaviour changes and retest what they touch (exports, tree pages, e2e on busy tables, CC custom tools, model ids) | checked |
| A11 | `pnpm typecheck && pnpm format && pnpm lint:all && pnpm test --run`, `pnpm build:next`, boot, click through | all green; commit |

## Part B — to 2.0

| # | Step | Done when |
|---|---|---|
| B1 | Bump to 2.0 and `pnpm install` (done by the workspace rollout); `pnpm add -D tsx` if missing | `migrations/20261009_permissions.sql` is present |
| B2 | `pnpm exec wayvo authz-check` against a copy of the database | no blocking findings left unexplained |
| B3 | `pnpm exec wayvo codemod`, read the report, then `codemod --write` | bridges file, `LEGACY_BRIDGES` on `ServerConfig.permissions`, `<date>_legacy_bridges.sql` |
| B4 | Fix what the codemod only reports: `session.user.roles`, `useHasRole`, `isHidden`, `getUserRoles`, CC agent `roles`, `CC_*` / `MCP_*` role constants, raw role SQL, `user.ts` writer actors, synthetic sessions in jobs and tests | `pnpm typecheck` passes; the role-boundary test passes |
| B5 | `src/lib/common/permissions.ts`: `defineRoles`, `definePermissions` with `view` / `export` / `manage` per page, `defaultRoles`; list it on `ServerConfig.permissions` | boot validates the tree |
| B6 | `pnpm exec wayvo grants:new`, then `grants:new --write` | a new `<date>_permission_grants.sql` |
| B7 | `git mv` the admin page wrappers to their new groups; fix links | no wrapper under `admin/config`, `admin/monitoring`, `admin/audit-log` |
| B8 | Boot changes: remove uses of the removed DataSources and `syncMetrics`; one worker replica (`WAYVO_SERVER_MODES` with `worker`, or `RUN_SCHEDULER=true` when that is unset) | boots; `/admin/operations/jobs` runs `metricsEmbeddingRefresh` |
| B9 | UI: controls the user may not use stay visible and disabled with `useMissingPermission(P)`; client code handles HTTP 403 `PERMISSION_REQUIRED` | checked |
| B10 | Tests: `checkRoleBoundary`, sessions built with permissions (or `authorize` mocked) | green |
| B11 | Full gate, boot, click through as an administrator AND as a user with one ordinary role AND with no roles | each sees exactly what they should |

## Rules while upgrading

- **Never edit an applied migration** (core's or the app's). Core's are copied by
  `scripts/post-install.js`, which skips files that already exist — to refresh one, delete it and
  run `pnpm install`. Ship changes as a new migration.
- **Run `pnpm install` before the codemod and `grants:new`**: both name their migration to sort
  after every file in `migrations/`.
- **Fix the cause, not the check.** A boot error naming `roles`, `isHidden`, an access array or a
  non-strict input means the declaration is still 1.x — convert it; do not loosen the schema or
  disable the test.
- **`AUTHENTICATED` is not a placeholder.** It means "every signed-in user", as `all_users` did. A
  page or DataSource that only some roles should reach gets a permission (or, during the upgrade, the
  codemod's bridge).
- **Hand-written role checks become permissions, never role reads.** Only core reads role codes.
- **Commit per step.** With 1.8 installed, each Part A step ends with the gate passing. With 2.0
  installed, `pnpm typecheck` stays red until Part B removes the 1.x shapes (the codemod reads
  source and does not need it to compile): check each step's "done when" and run the full gate from
  B4 on. Do not push or publish unless asked.
