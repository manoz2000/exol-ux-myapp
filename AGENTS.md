# exol-ux-template — agent guide

The ExolUX app template: the starting point for a new [Exol](https://exol.com/) ExolUX app. It is the
Visibility app (`greenbox-software/exol-ux-visibility`) with its pages, read-model code, Command Center domain
and app migrations removed: sign-in, branding, navigation, core admin and Command Center, a placeholder
`/home`, and empty registries for actions, DataSources, metrics and jobs. A Next.js 16 app on `@wayvo-ai/core`,
installed from the tarball in `vendor/`. `CLAUDE.md` is the single line `@AGENTS.md`; edit only this file.

<!-- BEGIN @wayvo-ai/core: working practices (written by core `pnpm sync`; edit in core) -->
## Working practices (shared by every app on @wayvo-ai/core)

Whatever agent or editor you use, read and follow `.cursor/rules/working-practices.mdc` before you
start: shared databases and migrations, checks and tests, independent review, git and PRs, PR
screenshots on the `pr_assets` branch, deploying, core upgrades and the core gotchas every app hits.
Before you change an area, also read the matching rule in `.cursor/rules/*.mdc` (pages, stores,
DataSources, actions, permissions, tests, …) and the `wayvo-*` skill for it (`.cursor/skills/`,
the same files in `.claude/skills/`). Core ships these and `pnpm sync` overwrites them; put this
app's own conventions in `.cursor/rules/project.mdc`, which wins over them.

The next line imports the shared file for agents that expand `@` imports in AGENTS.md:

@.cursor/rules/working-practices.mdc
<!-- END @wayvo-ai/core: working practices -->
## App rules (read before you change anything)

- `.cursor/rules/project.mdc`: **read it first.** The ordered checklist for starting a new app from this
  template (rename, app id, placeholders, deployment files, schema), migrations, and the core gotchas learned
  building Visibility.
- `.claude/rules/core-package.md`: read before looking up a core API or upgrading core (vendored tarball,
  where core's source is, `pnpm core:vendor`).
- `.claude/rules/command-center-tools.md`: read before adding a Command Center tool with its own chat UI.
- `.cursor/rules/command-center-pattern.mdc` (core's): read before seeding or changing a Command Center domain,
  or turning the page assistant ("Ask AI") on for a page (wayvo-rs and the model provider, bare table names,
  guarded upserts, `pnpm wayvo cc:embed`, `useCommandCenterPage`, a failed model call). What is Exol's own is in
  `project.mdc`, "The assistant".
- `docs/onboarding/ExolUX Foundation Framework and Guardrails.md`: the guardrails every ExolUX app shares
  (pipeline, sign-in, database, Partner Hub) and the open items.
- `docs/onboarding/Build your first ExolUX app.md`: the walkthrough that builds a first app from this template,
  one prompt per step. The skill `exol-ux-first-app` (`.claude/skills/exol-ux-first-app/`, mirrored in
  `.cursor/skills/`) leads it; when someone asks to get started or build their first app, use the skill.

The next line imports `project.mdc` for agents that expand `@` imports in AGENTS.md:

@.cursor/rules/project.mdc

## What is in the template

- Pages go in `src/app/(secure)/(app)/` (today only `home`, whose cards point at the walkthrough); navigation in
  `src/components/sidebar/modules/appPortal.ts` (a page not listed there fails `checkPageAccess`), plus
  `commandCenterTeam.ts`. `(cc)` is Command Center; `(core)` and `src/app/api/(core)/` re-export core pages
  and routes.
- `src/app/(secure)/(app)/_shared/`: helpers list pages share. `hooks/use-list-bootstrap.ts` (page default filter
  without overriding a user's default saved view), `hooks/use-keyed-query.ts` (the status of one key's own query)
  and `lib/scrolling-list-layout.ts` (`classNames` for a list with cards above its table).
- `src/lib/common/app-id.ts` (`APP_ID`, the permission area; placeholder `changeMe`), `permissions.ts`,
  `ui-constants.ts` (`APP_NAME`, `APP_DESCRIPTION`).
- Empty registries: actions `src/lib/server/actions/index.ts`, DataSources `src/lib/server/ds/defs/index.ts`,
  metrics `src/lib/server/metrics/`, jobs `src/lib/server/jobs/`. There is no DataSource generator: a type, a
  definition, a module index and a registry entry are written by hand (`project.mdc`, `datasource-pattern.mdc`).
- Database: the app's schema, named first in `DB_SEARCH_PATH` (`DB_*` variables), holds core's `wv_*` / `cc_*`
  tables and the app's own; nothing creates the schema. The named database `datalake` (Exol's Datalake,
  read-only, `DATALAKE_DB_*` in `config/env.yml`) is configured; drop it if the app does not read it.
  `migrations/` holds only core's migrations and the assistant grants.
- No deployment files on purpose (no `.github/workflows/build.yaml`, no `deploy/`): copy them from an existing
  ExolUX app when the new app is ready (`project.mdc`, step 5).

## Commands

Standard scripts plus `pnpm core:vendor <version>` (upgrade core; never `pnpm add @wayvo-ai/core`),
`pnpm pubsub:emulator`, `pnpm check:unused`, `pnpm wayvo <command>` (core's CLI through `scripts/wayvo.ts`:
`pnpm wayvo grants:new` is a dry run of the grants migration for new `defaultRoles`, `--write` writes it;
`pnpm wayvo cc:embed` embeds the Command Center rules and example queries a migration seeded, `--check` only
counts them).
Migrations: `pnpm migrate` runs them (ask first on a shared database), `pnpm exec tsx scripts/migrate add <name>`
creates one, dated in UTC. `pnpm dev` (`scripts/dev.mjs`) opens the SSH tunnel to the QA databases when `DB_PORT` /
`DATALAKE_DB_PORT` name a tunnel port (`DEV_TUNNEL=0` skips it; needs the gcloud CLI), and runs the vendored
wayvo-rs beside `next dev` when `WAYVO_RS_EMBEDDED=1`; `pnpm dev:next` is plain `next dev`. It takes the port
from `APP_URL` and stops when a local `APP_URL` and the dev port (`PORT`, `-p`) differ (`DEV_CHECK_APP_URL=0`
skips the check); it also starts on Windows.

### wayvo-rs and the models

- **wayvo-rs** (`wayvo-rs/`, a vendored Rust service; `wayvo-rs/VENDORED.md`) makes embeddings with a local
  model. With `WAYVO_RS_EMBEDDED=1`, `pnpm dev` fetches the model (about 0.5 GB) and PDFium on the first run,
  runs `cargo build --release` at every start (quick when nothing changed), starts it on
  `127.0.0.1:<WAYVO_RS_PORT>` (default 8787) and passes `WAYVO_RS_URL` and `WAYVO_RS_TOKEN` to `next dev`. It
  needs Rust (rustup); without `cargo` it warns and Next.js starts alone. Through the tunnel it also needs
  `WAYVO_RS_PG_TLS_PIN_SHA256`. `GET /health` needs no token; every other route needs the bearer token, which is
  new at every start unless `.env` sets `WAYVO_RS_TOKEN`.
- **Models** come from code: `configureModelRegistry` in `src/lib/server/init/server-config.ts` calls core's
  `configureOpenRouterModels`, which reads `OPENROUTER_API_KEY` on the first AI request (`chat-default`, `fast`
  and `extract`: Claude Haiku 5.5; `smart`: Claude Sonnet 5.5). `managedAiModels: true` adds
  `/admin/integrations/ai-models`, where an administrator keeps a connection, models and role assignments in the
  app database (a connection's endpoint must be in `ai.allowedEndpoints`, `config/default.yml`). Both ways are
  supported; the code's models serve until "Use managed configuration" is pressed there. Connections, models and
  assignments alone change nothing. A key is the developer's: never type, print or ask for one.
- **What needs what, and what to read when an AI call fails:** `.cursor/rules/command-center-pattern.mdc`
  ("What must be running", "When a model call fails"). This template's agent has memory on
  (`(cc)/…/server/agents.ts`), so every Command Center and page-assistant message needs wayvo-rs; natural-language
  search on a list needs only a model (`fast`); the metrics' embeddings at server start need wayvo-rs too.
- **The agent prompt** (`src/app/(secure)/(cc)/command-center/[domainSlug]/[[...id]]/server/prompt.ts`) says the
  queries only read, the agent never changes data itself, and it runs a page action (a tool named `page_…`) when
  the page offers one. Keep it so, there and in a domain's base prompt: say the queries are read-only, not the
  agent. An explicit "the agent is read-only" or "cannot create records" makes the page assistant refuse to open
  a page's form.

## Gotchas

- Import hooks (`useQuery`, `useMutation`, …) from `@wayvo-ai/core/client`. `src/lib/core/client/useQuery.ts`
  and `src/components/core/WithActionData.tsx` are re-export shims kept for existing imports only.
- There is no app `PageShell` wrapper: import core's from `@wayvo-ai/core/ui/components`.
- Registered action handlers run through `/api/action` and never carry `'use server'`. There are no real
  browser RPCs today; `src/test/import-boundaries.test.ts` pins the list and fails on imports of the removed
  `/ui` and `/pages` barrels. `src/test/role-boundary.test.ts` fails on code that reads role codes.
- `src/test/app-id.test.ts` keeps `APP_ID` (`src/lib/common/app-id.ts`), `appId` in `config/default.yml` and the
  grants migration in step; `pnpm build` (`scripts/check-app-id.mjs`), boot and `pnpm migrate`
  (`src/lib/server/init/migration-target.ts`) refuse the template's placeholder id, and boot refuses a
  `DB_SEARCH_PATH` whose first schema does not exist.
- `e2e/` and `playwright.config.ts` are a stale template with no projects configured.
- `.cursor/rules/*.mdc` (all but `project.mdc`) and the `wayvo-*` skills are core's and are overwritten by its
  sync. The `exol-ux-first-app` skill is this repository's own: edit it in `.claude/skills/` and copy the same
  files to `.cursor/skills/`. Core's sync only writes the files it ships, so it leaves the skill alone.
- The first boot on an empty database needs `WAYVO_INIT_ADMIN_PASSWORD`; the user name is `admin`. Natural-language
  search is on for every list (`src/app/(secure)/layout.tsx`) and needs an AI model provider.
- Command Center has no domain and no page declares itself to the page assistant, so there is no "Ask AI"
  launcher yet (`.cursor/rules/command-center-pattern.mdc`, "The page assistant").

<!-- BEGIN:nextjs-agent-rules -->

## This is NOT the Next.js you know

This version has breaking changes — APIs, conventions, and file structure may all differ from your training data. Read the relevant guide in `node_modules/next/dist/docs/` (resolved from this file's directory; in monorepos the `next` package may not be visible from the repo root) before writing any code. Heed deprecation notices.

This block is written and re-added by `next dev` — verify at `node_modules/next/dist/server/lib/generate-agent-files.js`. Removing it from a diff only re-creates the uncommitted change; committing it with your work keeps the tree clean.

<!-- END:nextjs-agent-rules -->

<!-- BEGIN:nextjs-agent-upgrade -->

## Next.js upgrade reminders

Upgrade reminders emitted by this project's installed Next.js CLI during `next dev` or `next build` are part of the `experimental.agentUpgrade` workflow. Follow these reminders' instructions while respecting user instructions declining upgrades.

<!-- END:nextjs-agent-upgrade -->
