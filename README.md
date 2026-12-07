# ExolUX app template

The starting point for a new [Exol](https://exol.com/) ExolUX app: sign-in, branding, navigation, core admin and Command Center, with a placeholder home page and no app pages. Start with the checklist in [`.cursor/rules/project.mdc`](.cursor/rules/project.mdc).

**New to ExolUX?** [Build your first ExolUX app](docs/onboarding/Build%20your%20first%20ExolUX%20app.md) is a walkthrough that builds a small app from this template step by step, each step a prompt for Claude Code. It starts with the prompt under [Start a new app](#start-a-new-app).

Built with Next.js 16, React 19, TypeScript and PostgreSQL.
The contributor guide is [`AGENTS.md`](AGENTS.md), the only file to edit; [`CLAUDE.md`](CLAUDE.md) is the single line `@AGENTS.md`, which Claude Code expands.

## Prerequisites

- [Node.js](https://nodejs.org/) 24.13.0 or later
- [pnpm](https://pnpm.io/installation) — the only supported package manager (`packageManager` pins pnpm@11.5.3; `corepack enable` picks it up)
- No registry token for installs: the private `@wayvo-ai/core` package is committed as a tarball in `vendor/`. Only upgrading it (`pnpm core:vendor <version>`) needs a classic GitHub token with `read:packages`, in your user-level `~/.npmrc` (`//npm.pkg.github.com/:_authToken=…`); see [docs/github-packages-auth-setup.md](docs/github-packages-auth-setup.md).
- A PostgreSQL database with the `pgvector` extension (Command Center), and in it the app's schema, created before the first start (`CREATE SCHEMA <schema>`, with DDL rights for the app's database user). The app does not create it: with the schema missing, the tables land in `public` or the first start fails. `DB_SEARCH_PATH` names it.
- For the AI features (see [AI features](#ai-features-wayvo-rs-and-the-model-key)): a Rust toolchain ([rustup](https://rustup.rs)) to build the vendored wayvo-rs, and an OpenRouter API key on an account with credits.

## Start a new app

An app is a copy of this template in a repository of its own. Open the template in Claude Code and give it this prompt, with your app's name:

```text
Create a new app from the ExolUX template. Copy the repository exol-ux-template into a new repository named <exol-ux-name> next to it, with a fresh git history: one initial commit that names the template commit it came from. Keep it local for now: do not create a GitHub repository and do not push. Then install the dependencies with pnpm.
```

To create the GitHub repository as well, replace "Keep it local for now: do not create a GitHub repository and do not push." with "Then create the private GitHub repository greenbox-software/<exol-ux-name>, add it as origin and push main. Ask me to confirm the name and visibility before you create it."

Then open the new repository in Claude Code and run `/exol-ux-first-app` (the skill in `.claude/skills/exol-ux-first-app/`), which leads you through the remaining steps: rename, local database, tables, permissions, DataSources and pages (phase 1), then the shared `ux` database and a read-only page on the Datalake (phase 2), then wayvo-rs, a model provider, a Command Center domain and the page assistant (phase 3).

## Getting started

```bash
git clone <this repository>
cd <its folder>
pnpm install
```

**Starting a new app from this template?** Before the first `pnpm dev`, rename the package (`name` in `package.json`) and run `pnpm test --run`: the rename switches on a test that lists every placeholder still to replace, including the app id, which cannot be changed after the first boot. The full order, and the few values no test catches, are in the checklist in [`.cursor/rules/project.mdc`](.cursor/rules/project.mdc).

Create `.env.local` (gitignored) with at least:

```
DB_HOST=localhost
DB_NAME=app
DB_USER=postgres
DB_PASSWORD=postgres
DB_SSLMODE=disable
DB_SEARCH_PATH=changeMe,public
DATALAKE_DB_HOST=localhost   # Exol's Datalake (read-only); see env.example.txt for the full list
DATALAKE_DB_NAME=datalake    # on QA the database is named postgres
DATALAKE_DB_USER=postgres
DATALAKE_DB_PASSWORD=postgres
DATALAKE_DB_SSLMODE=disable
APP_SECRET=   # generate with: openssl rand -base64 32
```

Everything else comes from `config/default.yml`, `config/production.yml` — environment variables override it. Never commit credentials.

Start the app:

```bash
pnpm dev
```

When `DB_PORT` is `15432` or `DATALAKE_DB_PORT` is `25432`, `pnpm dev` first opens the SSH tunnel to the QA databases through the QA bastion (it needs the [gcloud CLI](https://cloud.google.com/sdk/docs/install) and signs you in when your credentials have expired). Set `DEV_TUNNEL=0` to skip it. On QA the Datalake endpoint is a pooler: set `DATALAKE_DB_SESSION_READ_ONLY=false` and leave `DATALAKE_DB_SEARCH_PATH` out (`env.example.txt` has the details). Starting the app applies every pending migration to the database `.env` names: on a shared database, check which first.

Open [http://localhost:3000](http://localhost:3000). `pnpm dev` listens on the port `APP_URL` names and stops when a local `APP_URL` and the dev port (`PORT`, `-p`) differ; to use another port, set both (`DEV_CHECK_APP_URL=0` skips the check). On an empty database the first start runs every migration and creates one user: sign in with the user name `admin` (not the email) and the password in `WAYVO_INIT_ADMIN_PASSWORD`, which must be set in `.env` for that first start (never in `config/default.yml`, which is committed). A new, empty schema is a first start again. After that, apply new migrations with `pnpm migrate`.

## AI features: wayvo-rs and the model key

Two things outside the app serve its AI features. Neither is needed to start the app.

**wayvo-rs** is a small Rust service, vendored in `wayvo-rs/` (see `wayvo-rs/VENDORED.md`), that turns text into embeddings with a local model. Command Center and the page assistant ("Ask AI") need it for every message: they embed the question to find the memories, business rules, example queries and knowledge-base passages that apply, and without it each message fails with "The embedding service is not available". Metrics in `src/lib/server/metrics/` are embedded at server start: after adding or editing one, restart `pnpm dev` with wayvo-rs up.

**The models** come from OpenRouter with one key, `OPENROUTER_API_KEY` (`src/lib/server/init/server-config.ts`): Claude Haiku 5.5 for the chat, the fast role and extraction, Claude Sonnet 5.5 for the smart role. An administrator can instead keep a connection, the models and their role assignments in the app, under Administration → Integrations → AI Models. Both ways are supported. The key serves every model until "Use managed configuration" is pressed there (the header then reads "Managed configuration in force"); setting up connections, models and assignments is not enough. With the managed configuration in force the key is not needed in `.env`.

| Feature | wayvo-rs | A model |
|---|---|---|
| Natural-language search on a list | no | yes (fast) |
| Command Center chat and the page assistant | yes | yes |
| Saving a business rule or example query in Command Center → Settings; `pnpm wayvo cc:embed` | yes | no |
| Everything else (lists, forms, export, admin pages) | no | no |

In `.env`:

```
WAYVO_RS_EMBEDDED=1            # pnpm dev builds and runs wayvo-rs beside next dev
WAYVO_RS_PORT=8787             # optional; give each app on one machine its own
WAYVO_RS_TOKEN=                # generate with: openssl rand -hex 32
WAYVO_RS_PG_TLS_PIN_SHA256=    # through the tunnel: the app database's certificate fingerprint (env.example.txt has the command)
OPENROUTER_API_KEY=
#OPENROUTER_BASE_URL=          # only when the key's workspace is tied to a region
```

With `WAYVO_RS_EMBEDDED=1`, `pnpm dev` (`scripts/dev.mjs`) downloads the embedding model (about 0.5 GB) and PDFium into `wayvo-rs/model` and `wayvo-rs/lib` on the first start, builds wayvo-rs with `cargo build --release` (a minute or two the first time, quick after that), starts it on `127.0.0.1:<WAYVO_RS_PORT>` and hands its address and token to `next dev`. Without `cargo` it warns and starts Next.js alone. wayvo-rs reads the same database as the app and always verifies its certificate, hence the pin when the database is reached through the tunnel, and it reads the bucket through `gcloud auth application-default login`. `pnpm dev:next` starts neither wayvo-rs nor the tunnel.

Set `WAYVO_RS_TOKEN` yourself: without it `pnpm dev` makes up a new token at every start, so `pnpm wayvo cc:embed`, run from a second terminal, cannot call wayvo-rs. That command embeds the Command Center business rules and example queries a migration seeded (a migration cannot reach wayvo-rs, and a row without an embedding is never retrieved); `pnpm wayvo cc:embed --check` only counts them and needs no wayvo-rs.

To check the setup:

- `curl http://127.0.0.1:8787/health` answers `{"embed":"ready","utils":"ready","db":"ready"}` (no token needed).
- Type a sentence in a list's search box and press Enter: the filters appear as chips (3 to 5 seconds in the sample). A second sentence refines the chips already there; clear them to start over.
- When an AI feature fails, the page shows a general message ("Plain-English search is not available right now", "An error occurred."); in development it ends with "Development only: …", the provider's HTTP status and code. The same status and code are in one server log line (`[AI] model call failed …`) and in the app database: `SELECT created_at, source, model_id, error FROM wv_ai_invocations ORDER BY created_at DESC LIMIT 5`. A key whose account has no credits (HTTP 402) shows there, and so does a key used on the wrong region (403). With the key in `.env`, `error` also holds the provider's message, redacted; under the managed configuration it holds the status and code only, and **Test** on the AI Models page repeats the call and shows the provider's own words.

The template has no Command Center domain and no page with the page assistant: phase 3 of the [walkthrough](docs/onboarding/Build%20your%20first%20ExolUX%20app.md) adds both.

## Commands

| Task | Command |
|---|---|
| Dev server | `pnpm dev` |
| Production build / start | `pnpm build` / `pnpm start` |
| Typecheck | `pnpm typecheck` |
| Lint / format | `pnpm lint:all` / `pnpm format` |
| Unit + browser tests | `pnpm test --run` (`pnpm test:browser` for the browser project only) |
| E2E tests (dev server running) | `pnpm test:e2e` (`pnpm test:e2e:ui` for the UI) |
| Visual regression | `pnpm test:visual`; update baselines with `pnpm test:visual:update` |
| Apply migrations | `pnpm migrate` |
| New migration | `pnpm exec tsx scripts/migrate add <name>` |
| Grants migration for new permissions | `pnpm wayvo grants:new` (dry run), then `pnpm wayvo grants:new --write` |
| Embeddings for Command Center rules and examples seeded by a migration | `pnpm wayvo cc:embed` (`--check` only counts) |

Before every commit: `pnpm typecheck && pnpm format && pnpm lint:all && pnpm test --run`. The `.husky/pre-commit` hook runs `pnpm typecheck` and `lint-staged`.

## Deploying

Apps deploy to the Exol GKE environment as the image the `Dockerfile` builds, through the shared Docker-to-GKE pipeline. Application secrets come from Secret Manager.

The template ships no deployment pipeline and no Helm values, so that a copy cannot be deployed by accident: an app adds its own `.github/workflows/build.yaml` and `deploy/values-<env>.yaml` when it is ready (see the checklist in [`.cursor/rules/project.mdc`](.cursor/rules/project.mdc)).

## Project structure

```
src/
├── app/                    Next.js App Router routes
├── components/             App components
├── lib/server/             actions/, ds/defs/ (DataSources), jobs/ (background jobs)
└── proxy.ts                request proxy (Next.js 16's middleware)
migrations/                 SQL migrations
config/                     app configuration (YAML; env vars override)
e2e/                        Playwright specs
.github/workflows/          ci.yml
```
