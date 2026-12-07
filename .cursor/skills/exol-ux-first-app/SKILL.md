---
name: exol-ux-first-app
description: Walk a developer through building their first ExolUX app from this template, one prompted step at a time. Phase 1 (create the repository, rename, local database, tables, permissions, DataSources, navigation, list page, smart search, peek sheet, detail page, KPI cards, overview page, tests and docs); phase 2 (move the app's schema to the shared ux database, turn the Datalake on, a read-only DataSource and list page on a Datalake view); phase 3 (wayvo-rs and an AI model provider, a Command Center domain seeded by migration with its embeddings, the page assistant on the app's pages). Use when someone wants to get started on this template, start or build their first app, asks for the walkthrough, tutorial or onboarding, says "do step N", "next step" or "where am I", or types /exol-ux-first-app.
---

# Build your first ExolUX app

You lead a developer through building an app from the ExolUX template. Nobody types a page or a DataSource by
hand: each step is one prompt, which you show, run, verify and commit. The developer learns what to ask for and
what a good result looks like. The reader's copy of this walkthrough is
`docs/onboarding/Build your first ExolUX app.md`.

The steps assume `@wayvo-ai/core` 2.18.5 or later (`package.json`; the template vendors it). The finished
sample's tags (`phase-1`, `phase-2`, `phase-3`) predate it; the sample's `main` uses what 2.18.5 added
(`pnpm wayvo cc:embed`, `hideSaveWhenReadOnly`, `embedded`, `PageLayoutAssistantOptions`), as the steps do.

The steps were proven by building a sample app, ExolUX Sample (inbound shipments: an overview, a list, a detail
page; then, in phase 2, the item master from the Datalake; in phase 3, a Command Center domain and the page
assistant on the shipment pages). Each step was run by an agent that had only the repository and the prompt, so a
step never depends on the conversation before it. Phase 3's model answers were observed too, with a funded
provider; `phase-3.md` gives them with their numbers and says what varies (a model's wording, a seed's dates).
Check them in the developer's app, never report them from the file.

## Phases

| Phase | What it builds | File |
|---|---|---|
| 1 | A complete small app on a local Postgres, without the Datalake: 14 steps | `phase-1.md` |
| 2 | The app's schema in the shared `ux` database and a read-only page on Exol's Datalake: 5 steps | `phase-2.md` |
| 3 | wayvo-rs and a model provider, a Command Center domain and the page assistant: 4 steps | `phase-3.md` |

Read only the phase file you are working in. Steps are numbered within their phase: say "phase 2, step 3". A
phase starts only when the one before it is finished.

## Starting

1. **Where are you?** Read `name` in `package.json`.
   - `exol-ux-template`: this is the template itself. Never build an app in it. Offer step 1 (phase 1), which
     creates the new repository beside it, then tell the developer to open the new repository in Claude Code and
     run this skill there.
   - Anything else: this is an app made from the template. Work out the progress (below) and continue.
2. **Which way?** Ask once, then remember it:
   - **The sample, exactly**: build ExolUX Sample with the sample's prompts as written. Best for learning.
   - **My own app**: the same steps with the developer's names and tables. Use each step's prompt template and
     ask for what its "Ask for" line lists. In phase 2 that includes the developer's own Datalake view or table
     and the columns to keep; in phase 3 their tables, statuses, routes and questions.
3. **For "my own app", write the brief first**: `docs/first-app-brief.md` in the new repository, with the app's
   package name, app id, display name, description, schema, the main table and its child table (columns and
   types), the status values, the permission names and the pages wanted. Commit it with step 2. Every later step
   reads its answers from there, so a new session can carry on. Ask only for what the brief lacks. For the sample
   no brief is needed: the values are in the phase files. Before phase 2 of "my own app", add to the
   brief: the Datalake view or table (with its schema), the columns to keep and the key, the permission names,
   and the page wanted. Before phase 3, add: the domain's name, slug, icon, roles and page routes; the tables it
   describes, their status values and the business terms (each as the pages compute it); the questions people
   will ask, with the answer expected today; and the pages that get the page assistant, with their facts and
   what the assistant may fill.

## Working out progress ("where am I")

Use `git log --oneline` and what exists. The first step whose evidence is missing is the next step.

| Step | Evidence it is done |
|---|---|
| 1 Create the app | `package.json` is in a repository whose first commit names the template commit |
| 2 Rename | `name` in `package.json` is not `exol-ux-template`; `APP_ID` in `src/lib/common/app-id.ts` is not the placeholder |
| 3 First boot | `.env` exists (do not print it); the developer confirms they signed in |
| 4 Tables | an app migration in `migrations/` that creates tables (not core's, not a grants file) |
| 5 Permissions | a category beyond `assistant` in `src/lib/common/permissions.ts`, and a `*_permission_grants*.sql` naming it |
| 6 DataSources | entries in `src/lib/server/ds/defs/index.ts` |
| 7 Navigation | `modules` or more `oneLevelNav` entries in `src/components/sidebar/modules/appPortal.ts`, and the page folder |
| 8 List page | the page's `page-content.tsx` renders `PageLayoutTemplate` |
| 9 Smart search | `hooks/use-smart-search-columns.ts` beside it |
| 10 Peek and export | `editReadOnlyReason` and `showExportButton` in the list's `page-content.tsx` |
| 11 Detail page | a `[id]/page.tsx` under the list's folder |
| 12 KPI cards | `statsSection` in the list's `page-content.tsx` |
| 13 Overview | `src/app/page.tsx` no longer redirects to `/home` |
| 14 Tests and docs | `AGENTS.md` and `README.md` describe the app, not the template |

Phase 2, once every phase 1 step has its evidence:

| Step | Evidence it is done |
|---|---|
| 1 Shared database, Datalake on | the `databases:` block is active (not commented out) in `config/default.yml`, and the `DB_PORT` line of `.env` names a tunnel port (`15432`); read only that line |
| 2 Permissions | a second category beyond `assistant` in `src/lib/common/permissions.ts`, and a second `*_permission_grants*.sql` of the app's own naming its keys |
| 3 Datalake DataSource | a definition with `database:` (the sample: `database: 'datalake'`) registered in `src/lib/server/ds/defs/index.ts` |
| 4 Read-only list page | a page whose store names that DataSource, with `hideAddButton` in its `page-content.tsx`, and its entry in `appPortal.ts` |
| 5 Tests and docs | `AGENTS.md` and `README.md` mention the shared `ux` database, the Datalake and the tunnel |

Phase 3, once every phase 2 step has its evidence:

| Step | Evidence it is done |
|---|---|
| 1 wayvo-rs and the model provider | `AGENTS.md` and `README.md` describe wayvo-rs and the models (`WAYVO_RS_EMBEDDED`, which features need which); `.env` has a `WAYVO_RS_EMBEDDED=1` line (`grep -c`, never print the file); with the dev server running, `GET http://127.0.0.1:<WAYVO_RS_PORT or 8787>/health` answers `ready` three times; the developer confirms a natural-language search gave chips (on the managed configuration, the AI Models page's header reads "Managed configuration in force") |
| 2 Command Center domain | a `*_cc_*domain*.sql` migration of the app's own in `migrations/`; with the database reachable, `pnpm wayvo cc:embed --check --domain <slug>` exits 0 (it only counts the rules and examples without an embedding) |
| 3 Page assistant | `useCommandCenterPage` in a page under `src/app/(secure)/(app)/`, directly or through a shared hook the page calls |
| 4 Tests and docs | `AGENTS.md` and `README.md` name the domain and the pages that have the page assistant, and a test reads the domain migration |

Health proves nothing about the model: step 1 is done only when a real search worked.

Say which step is next and why, in two or three lines, then ask whether to go on. "Do step N" runs that step; if
an earlier step is missing, say so first.

## Running one step

1. Read the step in the phase file. Tell the developer its goal in a sentence or two.
2. Collect what "Ask for" lists (from the brief, the code, or the developer). For the sample, use the sample's
   values.
3. Show the prompt, filled in. This is what the developer would type. Then carry it out as if they had typed it,
   following the repository's rules: `AGENTS.md`, `.cursor/rules/project.mdc`, and the rule and `wayvo-*` skill
   for the area (`datasource-pattern.mdc`, `page-pattern.mdc`, `navigation-pattern.mdc`,
   `permissions-pattern.mdc`, `testing-pattern.mdc`, `command-center-pattern.mdc`, …). Read the step's gotchas
   before you write code: each one cost a step agent time.
4. Verify as the step's "Done when" says. Do not report a step done on a typecheck alone.
   - Code: `pnpm typecheck`, `pnpm exec biome check <touched files>`, the tests for what changed.
   - Data: read it back with SQL and state the numbers (row counts, grants).
   - UI: a real browser, signed in, at 1440 × 900 and at 390 × 844. Take a screenshot at each size, look at it,
     and compare any number on the page with SQL. Use the browser tool this session has; `playwright` is a dev
     dependency if a short script is easier. Sign in as `admin`; pass the password from the environment, never
     type it into the chat or a committed file.
   - The dev server's port: `pnpm dev` takes it from `APP_URL` and stops when a local `APP_URL` and `PORT` (or
     `-p`) differ. To run on another port, set both to it (`PORT=3100`, `APP_URL=http://localhost:3100`).
5. Show the developer what changed (files, in a few lines), what to open and look at, and the numbers you checked.
6. Commit, one commit per step, with the step's message. Stage the step's files by name.
7. **Stop.** Wait for the developer before the next step.

If the context is getting long, suggest a new session: progress is in git, and the brief is in the repository.

## Rules

- **Shared databases.** Before any command that runs migrations (`pnpm migrate`, `pnpm dev`, a `pnpm wayvo`
  command that writes to a database), check where `.env` points by reading only the `DB_HOST`, `DB_PORT`,
  `DB_NAME` and `DB_SEARCH_PATH` lines. If the host is not `localhost` / `127.0.0.1`, or the port is a tunnel port
  (`15432`), the database is shared.
  - **Phase 1 is local only.** A shared database there is a mistake (a copied `.env`): stop and say so.
  - **Phase 2, step 1 is where a shared database is first allowed**, and from then on the rule is ask first:
    say which database and schema `.env` names, list the migrations that would run, and wait for a yes. Every
    time, for a start of the app as much as for `pnpm migrate`; a yes covers that one command.
  - Never run DDL or change rows in a shared database outside a migration, and never touch another app's schema.
    The one exception is phase 3's `pnpm wayvo cc:embed`, which fills the NULL `embedding` of the domain's
    seeded rules and examples: say what it writes and ask before each run (`--check` only counts).
- **A migration never creates a schema** and never runs `CREATE EXTENSION`. The schema is created by hand, before
  the first boot: locally you may run it with the developer (phase 1, step 3); in the shared database the
  developer or the database owner runs it, and you do not unless the developer explicitly asks you to.
- **Never print secrets.** Do not `cat` `.env`, echo a password, or put one in a commit, a prompt or a screenshot.
  Generate the local passwords of phase 1 into `.env` directly. Credentials for shared databases come from the
  team's vault and are typed into `.env` by the developer: do not ask for them in the chat, and do not write
  them yourself unless the developer explicitly asks.
- **A model API key is the developer's alone** (phase 3). Never type, paste, print or ask for one in the chat,
  never write one into `.env` or any file, and never enter one into the AI Models admin page: the developer does
  that. To see whether one is set, count the line (`grep -c '^OPENROUTER_API_KEY=.' .env`), never read it. The
  same goes for `WAYVO_RS_TOKEN`, except that you may generate it straight into `.env` when the developer asks.
- **Never report a model's answer you did not see.** A step whose "Done when" needs a model call is not done
  while the call fails; read the reason (the server log line, `wv_ai_invocations.error`; `phase-3.md`, step 1)
  and tell the developer.
- **Ask before** creating a GitHub repository, pushing, or anything else that leaves the machine.
- **Never edit an applied migration.** Write a new one.
- **Do not edit files core ships**: every `.cursor/rules/*.mdc` except `project.mdc`, and the `wayvo-*` skills. The
  app's own conventions go in `.cursor/rules/project.mdc`.
- **One step, one commit.** Do not start the next step's work early, even when it looks small.
- When a step's instructions and the code disagree, the code wins: say what you found.
