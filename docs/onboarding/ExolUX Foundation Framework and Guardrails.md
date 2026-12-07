# ExolUX Foundation: Framework and Guardrails

Every ExolUX app is built from one foundation: a pinned Foundation package plus development, testing and deployment guardrails, with each app in its own repo and container. This document lists each guardrail and the file where it lives in the app template, so the infra, DevOps and engineering teams can review, own and extend it.

- **Source:** the ExolUX app template (package `exol-ux-template`, in `greenbox-software/exol-ux-template`) and Exol's shared pipeline (`greenbox-software/shared-github-actions`, pinned at `eep-v1`), checked on 18 Nov 2026. The template is the Visibility app (`greenbox-software/exol-ux-visibility`) with its pages, read-model code, Command Center domain and app migrations removed.
- **Status:** a working draft for the framework walkthrough. What the template already settles is stated as fact. What it doesn't settle is marked **Proposed** (a default to confirm) or **Open** (a decision for Exol), and collected under Gaps and open items.
- **Audience:** engineers starting or reviewing an ExolUX app, and the teams that run its pipelines and infrastructure.

## Architecture overview

Each app starts from one template, lives in its own repo and runs in its own container with its own pipeline. Sign-in, Partner Hub and Exol's Datalake are shared.

&#91;embedded content: ExolUX Foundation · template, apps, containers, shared runtime\]

- **ExolUX Foundation package:** the shared package every app is built on (data sources, stores, actions, sign-in, admin pages, Command Center). Each app commits one exact version as a tarball in `vendor/` (2.12.0 in the template) and upgrades on its own schedule.
- **Stack:** TypeScript on Next.js 16 (App Router) and React 19, running on Node.js 24 with pnpm 11, built on the Foundation package. UI and server code live in one codebase per app.
- **What the template ships:** the shell only. Sign-in, branding, navigation, the Foundation's admin pages and Command Center, with a placeholder `/home` page and empty registries for actions, DataSources, metrics and jobs.
- **Partner Hub** (apps.exol.com), the future state: one central app that manages each partner's identity provider, users, sessions and `partner_id` for every ExolUX app. Apps will take the signed-in user and partner scope from it instead of keeping their own.
- **Sign-in today:** Okta (OpenID Connect) straight to each app, limited to `exol.com` accounts (`OIDC_*` in `deploy/values-<env>.yaml`), with each app holding its own users and sessions. The template doesn't call Partner Hub yet; the hand-off and API contract are **Open** (see Gaps).
- **App database:** one schema per app, named by `DB_SEARCH_PATH`, holding the Foundation's own tables (`wv_*`, `cc_*`: users, sessions, roles, audit) and the app's tables. Visibility uses schema `visibility` in database `ux` on AlloyDB.
- **Exol's operational data:** read-only, from the Datalake, configured as the named database `datalake` (the `canonical_models` views, owned by Exol). There are no cross-database joins.
- **Container:** one image per app. It also runs the embedding service (for Command Center) beside Next.js on loopback, as an interim arrangement.

## Development guardrails

One guide, `AGENTS.md`, is read by every AI coding tool (Claude, Cursor, Codex). It points to the detailed pattern rules and skills below, so people and agents write code the same way.

| Guardrail | What it does | Where it lives |
| --- | --- | --- |
| Agent guide | Single source of truth for contributors and AI agents: stack, structure, commands, architecture, coding standards, required checks, do-not-touch list | `AGENTS.md` (`CLAUDE.md` is one line, `@AGENTS.md`; `.cursorrules` points to it) |
| App rules | The app's own rules: the checklist for starting an app from the template, migration rules, and the Foundation gotchas found building Visibility. The Foundation's rule sync never overwrites it | `.cursor/rules/project.mdc` (imported by `AGENTS.md`, so Claude reads it too) |
| Pattern rules (Cursor) | 26 shared rule files from the Foundation: architecture, data sources, stores, store staging, pages, multi-tab detail pages, table columns, server actions, API error handling, external APIs, permissions, feature flags, profile options, config externalisation, dates, named parameters, UUIDs, server logging, messaging, object storage, secondary databases, MCP, metrics, workflow SSE, testing | `.cursor/rules/*.mdc` |
| Pattern rules (Claude) | 16 rule files covering a subset of the same patterns, plus Command Center tools, custom SSE channels and where the Foundation's source lives | `.claude/rules/*.md` |
| Skills | Consolidated guides for data, UI, Next.js and testing patterns, React best practices, and upgrading the Foundation package | `.claude/skills/`, `.cursor/skills/` |
| Coding standards | Strict TypeScript, named exports, named-params object for 3+ params, the Foundation's toast and logger helpers, no `console.log`, no enums, Tailwind only, `generateUUID()` for IDs, `pnpm` only | `AGENTS.md` › Coding Standards |
| Structure tests | Tests that fail the build when the code breaks a structural rule: removed Foundation entry points and stray `'use server'`, raw `BEGIN`/`COMMIT`, role checks, one app id everywhere, no template placeholder left behind | `src/test/*.test.ts` |
| Do-not-touch list | Generated and managed files are never hand-edited (`.next/`, `node_modules/`, `pnpm-lock.yaml`, `next-env.d.ts`); credentials never committed | `AGENTS.md` › Do-Not-Touch |
| Foundation change rules | How and when the Foundation package may be changed and published (only when asked) | `AGENTS.md` › Core Package Changes |

- **Rule sets:** `.cursor/rules/` is the canonical set. The Foundation ships it, and only `project.mdc` belongs to the app. `.claude/rules/` is kept by hand and already lags (16 files against 27). **Proposed:** stop hand-keeping it and have Claude read the Cursor rules through `AGENTS.md` imports, as it already does for `project.mdc`.
- **Review checklist for AI-written pull requests:** not in the template; there is no pull request template file. **Proposed:** add `.github/pull_request_template.md` carrying the description from Working process (what changed, files outside the app's folders, gates run, migrations, screenshots).

## Testing guardrails

Checks run at three points: on every commit (a local hook), before every commit by rule (`AGENTS.md`), and on every pull request (GitHub CI plus Exol's shared pipeline).

| Gate | When it runs | What it checks | Where it lives |
| --- | --- | --- | --- |
| Pre-commit hook | Every `git commit` | The Foundation package is the vendored tarball (not a local link or a registry version); type check of the whole tree; format, lint and React-hooks lint on staged files | `.husky/pre-commit`, `.lintstagedrc` |
| Required checks | Before every commit, by rule | `pnpm typecheck && pnpm format && pnpm lint:all && pnpm test --run` | `AGENTS.md` › Required Checks |
| CI | Every pull request (opened or updated) | Install (no registry token), type check, lint (Biome and React hooks), all Vitest projects | `.github/workflows/ci.yml` |
| Image build and dry run | Every pull request to `develop`, `main` or `hotfix/**` | Builds the container image (which runs `pnpm build`), scans it with Trivy, and runs a server-side Helm dry run with the target environment's values file. Nothing is pushed or deployed | `.github/workflows/build.yaml` → shared `eep-docker-to-gke.yaml` |
| Unit tests | Locally and in CI | Logic, data sources, the structure tests above | Vitest project `unit` (`vitest.config.ts`) |
| Browser tests | Locally and in CI | Components and hooks rendered in real Chromium (`*.browser.test.tsx`) | Vitest project `browser` |
| End-to-end and visual tests | Not usable yet | `e2e/` holds only support helpers and `playwright.config.ts` has no projects, both left from an earlier app | `e2e/`, `playwright.config.ts` |
| Unused code | On demand (`pnpm check:unused`) | Dead exports and dependencies | `knip.json` |

- **Build in CI:** covered. The shared pipeline builds the image on every pull request, so a failing `pnpm build` blocks before merge.
- **End-to-end and visual tests:** the template has none to run. **Proposed:** each app writes its first signed-in journey with its first page, run nightly against dev (`E2E_BASE_URL`) rather than as a merge gate, until the suite is stable.
- **Branch protection:** none yet. On 18 Nov 2026 the repo had no branches pushed and only the organisation ruleset, which blocks transfer, deletion and visibility changes. **Proposed:** on `develop` and `main`, require the `CI` and shared-pipeline checks and one approving review. Owner: Exol repo admins.

## Deployment

Exol's shared pipeline builds one container image per app, pushes it to Artifact Registry and deploys it with the shared `exol-chart` Helm chart and one values file per environment. The app's repo holds only a short workflow that calls it, the `Dockerfile` and the values files.

| Trigger | Environment | Image |
| --- | --- | --- |
| Pull request to `develop` or `main` | None: build, scan and Helm dry run against dev or QA | Not pushed |
| Push to `develop` | dev | Built, tagged with the 12-character commit SHA |
| Push to `main` or `hotfix/**` | QA | Built, tagged `qa-<sha>` |
| Tag `vX.Y.Z-rcN` | preprod | The commit's `qa-<sha>` image, re-tagged. No rebuild |
| Tag `vX.Y.Z` | prod | The commit's `qa-<sha>` image, re-tagged. No rebuild |
| Tag `sandbox-vX.Y.Z` / `dr-vX.Y.Z` | sandbox / DR | The commit's `qa-<sha>` image, re-tagged |

1. **Build the image** from the `Dockerfile`: a multi-stage Node 24 build with no build secrets, run as non-root user 1001 under `tini`. Changes that touch only `docs/` or Markdown files skip the pipeline on push.
2. **Scan and push** to Exol's Artifact Registry.
3. **Deploy** with `helm upgrade --install` of `exol-chart` into namespace `<env>-<namespace_suffix>` on cluster `<env>-exol-oms-app-ap-cluster`, using `deploy/values-<env>.yaml`. Helm doesn't wait for the rollout, so a green job doesn't prove the pod started: check the pods.
4. **Start-up:** `scripts/docker-entrypoint.sh` exports the Secret Manager files mounted at `/mnt/secrets` as environment variables, builds `DATABASE_URL` from the `DB_*` values, starts the embedding service, then starts Next.js. The app listens on 8080 in the cluster (`PORT`), because the shared VPC only admits load balancer health checks on a few ports.
5. **Migrations run at app start-up** in the target database (see Database and migrations).

| Piece | What it does | Where it lives |
| --- | --- | --- |
| Container image | One image per app | `Dockerfile`, `.dockerignore`, `scripts/docker-entrypoint.sh` |
| Pipeline call | Names the image, namespace suffix and Kubernetes service account, then hands over to the shared pipeline | `.github/workflows/build.yaml` |
| Shared pipeline | Branch and tag rules, build, Trivy scan, push, promote, Helm deploy | `greenbox-software/shared-github-actions` (`eep-v1`), owned outside the app's repo |
| Shared Helm chart | One deployment definition for every app; each app adds only its values files | `exol-chart` in Exol's Helm registry, owned outside the app's repo |
| Values per environment | Host name, probes, resources, secret names, non-secret environment | `deploy/values-<env>.yaml` (the app adds these; the template has none) |
| Namespace, identity, gateway, certificate, bucket, secrets | Created by Exol's Terraform before the first deploy | `greenbox-software/iac-oms-app`, owned outside the app's repo |

- **Environments after QA:** the pipeline already has them: a version tag promotes the QA-tested image to preprod, prod, sandbox or DR without a rebuild. Each needs its own `deploy/values-<env>.yaml` and its secrets in that project. **Open:** who may push release tags and whether a release needs an approval step.
- **The template ships no deployment files:** it has no `.github/workflows/build.yaml` and no `deploy/values-<env>.yaml`, so a copy of the template cannot be deployed by accident. A new app copies both from an existing ExolUX app and sets its own image and release name, namespace suffix, service account, host, database user and schema, app secrets and Okta client id (see Starting a new app). A pull request to `main` fails its dry run until `deploy/values-qa.yaml` exists.
- **Rollback:** migrations are forward-only (an applied file is never edited), and reverting an image doesn't undo them. **Proposed:** keep every migration compatible with the previous image (add first, remove in a later release), so rolling back means re-deploying the previous image; take a database backup before each production release.
- **Monitoring and health:** the template gives `/api/ping` (start-up, readiness and liveness probes, and the load balancer health check), `/api/health` (the Foundation's check, which reports the database pools) and structured logs on stdout at `LOG_LEVEL`. Load balancer request logging is on in the values file. Alerts and dashboards are not defined anywhere. **Proposed:** Exol DevOps adds per-app alerts on restarts, failed probes and 5xx rate in Cloud Monitoring.

## Database and migrations

Each app owns one schema and changes it only through dated SQL migrations in its repo, which run automatically when the app starts.

- **Migrations:** plain SQL files in `migrations/`, named by UTC date. `pnpm exec tsx scripts/migrate add <name>` creates one; `pnpm migrate` applies pending ones. They run sorted by file name, each in its own transaction, under an advisory lock, and an applied file is checksum-checked, so it is never edited. Some are held behind feature flags.
- **What the template carries:** the Foundation's migrations (copied in by `postinstall`) and one app migration, the assistant's permission grants. An app's first own migration creates its tables.
- **Exol's operational data:** read through the `datalake` named database, which the Foundation opens read-only. Its pooler refuses session settings, so the protection is the role itself, which has no write grants. An app that doesn't read the Datalake removes it from `config/default.yml` and `config/env.yml`.
- **Database role:** the app's role needs DDL rights in its own schema, and the `vector` extension must exist (its types live in `public`, so the search path is `<schema>,public`). The database owner prepares the role, schema and extension.
- **Rule in practice:** starting the app, locally or in a pod, applies pending migrations to whatever database it points at. On a shared database, list pending migrations and ask first.
- **Shared tables:** there are none today. Each app's schema has its own copy of the Foundation's users, sessions, roles and audit tables. In the future state Partner Hub owns partners, users, sessions and `partner_id` centrally, and apps stop keeping their own. **Open:** how apps read them (Partner Hub's API or a shared schema), what stays per app (roles and grants), and whether MDM gets its own schema.
- **Per-app database users:** each app connects as its own user (`DB_USER`; `ux-app-user` for Visibility). **Proposed:** the database owner limits each app's role to its own schema and sets a connection limit and statement timeout on the role, so one app can't starve the cluster. **Open:** whether a new app gets its own database or a schema in `ux`.
- **Reading other apps' data:** **Proposed:** no app reads another app's schema. Reads of operational data go through Datalake views; app-to-app traffic uses the Foundation's messaging (outbox and inbox over Pub/Sub, switched on in the template but with no events yet) or the external REST API (`/api/ext`).
- **Migration review in CI:** none. No pull request check touches a database. **Proposed:** a CI job that boots the app against a throwaway Postgres with `pgvector`, which applies every migration from empty and fails the pull request if one breaks.

## Foundation package versioning

Each app depends on one exact, published version of the ExolUX Foundation package and moves to a newer one deliberately, so a Foundation change never reaches every app at once.

- **Pinned and vendored:** the published package is committed as a tarball in `vendor/` and `package.json` points at that file. The pre-commit hook refuses a commit that points anywhere else (a local link, a registry version or a range).
- **No token to build:** installs, CI and the Docker build read the committed tarball. Exol's shared pipeline passes no build secrets, which is why the package is vendored.
- **Upgrading an app:** `pnpm core:vendor <version>` downloads that version from GitHub Packages, replaces the tarball and updates `package.json` and the lockfile; commit the three together, then run the full gates. Only the person upgrading needs a `read:packages` token (`docs/github-packages-auth-setup.md`). Never add the package with `pnpm add`, which points the app back at the registry. The upgrade skill in `.claude/skills/` walks an agent through a major upgrade.
- **Publishing the Foundation:** Wayvo owns and publishes the Foundation package from its own repo, only when asked. A new release never reaches an app by itself; every app upgrades itself.
- **Changelog:** the Foundation package keeps a `CHANGELOG.md`, release by release, with anything an app must do on upgrade marked **Action needed**.
- **Build stamp:** `pnpm build` writes the build version into `src/lib/app-info.js`. That change is never committed with feature work.
- **Upgrade cadence:** **Proposed:** each app upgrades at least monthly and stays within one minor version of the latest Foundation release. After a major version, boot the app against a copy of its database before release, because type checks and tests don't catch everything a first boot does.
- **Requesting a Foundation change:** **Proposed:** Exol teams raise it with Wayvo; Wayvo ships it in a Foundation release, and the app picks it up with `pnpm core:vendor`.

## Working process

Every change, by a person or an agent, goes plan → build → gates → review → pull request → merge, then moves through the environments by branch and tag.

1. **Branch** from the latest `develop`.
2. **Plan first and get it approved:** the files to change (any outside the app's own folders called out with a reason), DataSource and migration changes, the rules behind each number, the links in and out, and the risks.
3. **Before screenshots** of every screen the change touches.
4. **Build.** Agents may work in parallel on separate files.
5. **Gates in order:** `pnpm typecheck` → `pnpm format` → `pnpm lint:all` → `pnpm test --run` → `pnpm build`.
6. **Independent review:** up to three rounds of automated code review; fix the findings and rerun the gates.
7. **After screenshots** with the same shot list, plus a link audit: every link into and out of the screen is followed, and the count at the source must match the rows at the target.
8. **Migration check** before any app start against a shared database.
9. **One commit, rebased** on the latest `develop`. Stage files by name; the build stamp and hand edits to the lockfile stay out.
10. **Pull request to `develop`** with a fixed description: what changed, files outside the app's folders and why, rule texts, link audit, verification (gates, review rounds, migrations), open items, and a before/after screenshot table. `CI` and the image build and dry run must be green.
11. **Merge to `develop`** deploys to dev. A pull request from `develop` to `main` deploys to QA. A version tag on the QA-tested commit promotes it to preprod and prod.

- **Reviewers:** **Open:** who reviews and approves on the Exol side. **Proposed:** one approving review on every pull request, and a `CODEOWNERS` file that adds a second reviewer for `migrations/`, `deploy/`, `.github/` and `vendor/`.
- **Screenshots:** **Proposed:** attach them to the pull request itself, so nothing binary is committed to the repo.

## Starting a new app

The steps for an app made from the template, in outline. The checklist to follow is "Starting a new app from this template" in `.cursor/rules/project.mdc`: it has the exact files, values and order, and where this outline and it differ, it is right. Appointments is the first app to go through it. A developer new to ExolUX starts with [Build your first ExolUX app](Build%20your%20first%20ExolUX%20app.md), a walkthrough that does these steps with Claude Code, one prompt per step.

1. **Create the repo** under `greenbox-software` from the template.
2. **Rename the app** before the first boot: the package, the app id, the names and the values no test catches (`project.mdc`, steps 1 to 4). Roles and grants are stored under the app id, and an applied migration can't be edited.
3. **Keep the Foundation version:** the template's vendored Foundation package comes with the repo.
4. **Database:** the database owner creates the app's schema, role and the `vector` extension. The first start applies the Foundation's migrations and creates the `admin` user.
5. **Infrastructure:** Exol's Terraform (`iac-oms-app`) creates the namespace, service accounts, gateway, certificate, bucket and secrets, and each secret gets a version. A missing secret leaves the pod stuck in `ContainerCreating`.
6. **Deployment:** the template ships neither file (`project.mdc`, step 5). Copy `.github/workflows/build.yaml` from an existing ExolUX app and set the image name, namespace suffix and service account in it, then write `deploy/values-<env>.yaml` for each environment (host, secrets, database, Okta).
7. **Sign-in:** register `<APP_URL>/api/auth/oidc/callback` and the `<APP_URL>/login` sign-out redirect in Okta.
8. **Build the app:** pages in `src/app/(secure)/(app)/`, navigation in `src/components/sidebar/modules/appPortal.ts`, permissions in `src/lib/common/permissions.ts`, actions, DataSources and metrics under `src/lib/server/`. Command Center ships without a domain, so create the app's own.
9. **First pull request:** a minimal page through the full working process, so CI, the image build and the dev deploy are proven before feature work starts.

- **What is automatic today:** two tests catch an unfinished rename. `src/test/app-id.test.ts` fails while the three app id locations disagree, and `src/test/template-placeholder.test.ts` fails on any `changeMe` left in the paths it scans once the package is renamed (`project.mdc`, step 1, lists them), which covers the deploy and workflow placeholders. The `CHANGE_ME` config values are not caught by a test. **Proposed:** a `pnpm init-app <id>` script that does steps 2 and 6 in one go.
- **What the template keeps and removes:** kept are the shell (sign-in, branding, navigation, the Foundation's admin pages, Command Center), the guardrails in this document, the Foundation's migrations and the `datalake` database config. Removed are every Visibility page group, its read-model code, its Command Center domain and its migrations.
- **Where the template lives:** its own repo, `greenbox-software/exol-ux-template`. It isn't flagged as a GitHub template yet. **Proposed:** flag it, and have Wayvo maintain it.

## Gaps and open items

The guardrails and the release path exist. What's missing is mostly ownership, the shared runtime and a few template clean-ups. Owners are proposed here and are to be agreed in the walkthrough.

| Gap | Area | Status | Proposed owner |
| --- | --- | --- | --- |
| Template repo flagged as a GitHub template | Foundation | Proposed | Wayvo |
| Template clean-up: `e2e/` scaffold | Foundation | To do | Wayvo |
| `values-<env>.yaml` and secrets for QA, preprod and prod, per app | Deployment | To do per app | App team with Exol DevOps |
| Who pushes release tags, and release approval | Deployment | Open | Exol DevOps |
| Rollback: backward-compatible migrations and a backup before production releases | Deployment, database | Proposed | App team, database owner |
| Alerts and dashboards per app | Operations | Proposed | Exol DevOps |
| Own database or shared database per app; role limits and timeouts | Database | Open | Exol database owner |
| What stays per app once Partner Hub owns users and sessions (roles, grants), and an MDM schema | Database | Open | Exol architecture with Wayvo |
| Migration boot test in CI | Database, CI | Proposed | Wayvo |
| First end-to-end and visual tests, run nightly against dev | Testing | Proposed | App team |
| Branch protection and required reviewers on `develop` and `main` | Process | Proposed | Exol repo admins |
| Pull request template and `CODEOWNERS` | Process | Proposed | Wayvo |
| One rule set for Cursor and Claude | Development | Proposed | Wayvo |
| Foundation upgrade cadence and change requests | Foundation package | Proposed | Wayvo with app owners |
| Partner Hub (future state): central partner IdPs, users, sessions and `partner_id`; the API contract, session hand-off and per-user facility access; wiring it into the template | Shared runtime | Open | Exol, with Wayvo for the template |
| Okta app per ExolUX app, and sign-out across apps | Shared runtime | Open | Exol identity team |
