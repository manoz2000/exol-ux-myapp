# Phase 1: a simple app on a local database

Fourteen steps, one commit each. No Datalake, no shared database, no AI model provider. Run them as `SKILL.md`
says: show the prompt, do the work, verify, show the result, commit, stop.

Each step has:

- **Ask for**: what the developer's own app needs named. For the sample, use the sample's values.
- **Prompt**: the template, with `<placeholders>`.
- **Sample**: the prompt that was run for ExolUX Sample, and what it produced.
- **Done when** and **Commit**.
- **Gotchas**: what that step actually hit, each with its fix.

The sample's values: package `exol-ux-sample`, app id `sample`, display name `ExolUX Sample`, description
"Sample ExolUX app: inbound shipments", schema `sample`, tables `inbound_shipment` and `inbound_shipment_line`,
permissions `P.inboundShipments.view` / `.edit` / `.export`, module `inbound`, pages `/inbound/overview`,
`/inbound/shipments` and `/inbound/shipments/<id>`. The finished sample is the repository
`greenbox-software/exol-ux-sample`, tag `phase-1`; if the developer has a checkout, its files are the worked
example for every step (ask where it is; do not assume a path).

| # | Step | Sample commit message |
|---|---|---|
| 1 | Create your app from the template | Start from exol-ux-template at `<commit>` |
| 2 | Rename the app | Rename the app: exol-ux-sample, app id and schema 'sample' |
| 3 | First boot on a local database | First boot: Datalake off until phase 2 |
| 4 | Tables and sample data | Migration: inbound shipment tables with sample data |
| 5 | Permissions | Permissions: inbound shipments view, edit, export, with grants |
| 6 | DataSources | DataSources: InboundShipment and InboundShipmentLine |
| 7 | Navigation | Navigation: Inbound group with a Shipments page shell |
| 8 | List page | Inbound shipments list page |
| 9 | Smart search | Smart search, saved views and a default filter on the shipments list |
| 10 | Peek sheet and export | Peek sheet on row click, and export |
| 11 | Detail page | Shipment detail page with lines |
| 12 | KPI cards | KPI cards on the shipments list |
| 13 | Overview page | Inbound overview page, the app's landing page |
| 14 | Tests, checks and docs | Tests, checks and docs for phase 1 |

---

## Step 1. Create your app from the template

Runs inside the template (package name `exol-ux-template`). It creates a new repository beside it; the skill is
then run again inside the new one. The same prompt is in `README.md` and the walkthrough doc, because a developer
may start before they have this skill.

**Ask for**: the new repository's name (`exol-ux-<name>`), and which variant:

- **Local only**: a copy with a fresh history, nothing pushed. What the sample did.
- **GitHub**: the same copy, then a repository in the `greenbox-software` organisation. Confirm the name and the
  visibility (private unless told otherwise) before creating it, and ask again before pushing.

**Prompt (local only)**

```text
Create a new app from the ExolUX template. Copy the repository exol-ux-template into a new repository named <exol-ux-name> next to it, with a fresh git history: one initial commit that names the template commit it came from. Keep it local for now: do not create a GitHub repository and do not push. Then install the dependencies with pnpm.
```

**Prompt (GitHub)**

```text
Create a new app from the ExolUX template. Copy the repository exol-ux-template into a new repository named <exol-ux-name> next to it, with a fresh git history: one initial commit that names the template commit it came from. Then create the <private|internal> GitHub repository greenbox-software/<exol-ux-name>, add it as origin and push main. Ask me to confirm the name and visibility before you create it. Then install the dependencies with pnpm.
```

**Sample**: the local-only prompt with `exol-ux-sample`. Result: one commit, "Start from exol-ux-template at
aea4798".

**How**

```bash
T=$(git -C <template> rev-parse --short HEAD)
mkdir <new> && git -C <template> archive HEAD | tar -x -C <new>
cd <new> && git init -b main && git add -A && git commit -m "Start from exol-ux-template at $T"
pnpm install
```

For GitHub, after the developer confirms: `gh repo create greenbox-software/<name> --private --source . --remote origin`,
then `git push -u origin main` after a second yes. `gh repo create --template` works only if the template
repository is flagged as a template on GitHub (`gh repo view greenbox-software/exol-ux-template --json isTemplate`);
do not rely on it.

**Done when**: the new folder has one commit, `pnpm install` finished, and `git status` is clean. Tell the
developer to open the new folder in Claude Code and run `/exol-ux-first-app` there.

**Gotchas**

- `git archive HEAD` copies committed files only. That is the point: no `.env`, no `node_modules`, no uncommitted
  work from the template. Never copy the template's `.env`: it may point at a shared database.
- If the template has uncommitted changes, say so before copying: the new app will not have them.
- Commit before `pnpm install`: the install sets up the pre-commit hook (typecheck and lint-staged), which is slow
  on a commit of every file.
- Do not `pnpm dev` yet. The app refuses to boot with the placeholder app id, and the id cannot change after the
  first boot.

---

## Step 2. Rename the app

**Goal**: make the copy the developer's app: names, app id, schema. Follows "Starting a new app from this
template" in `.cursor/rules/project.mdc`, steps 1 to 4.

**Ask for**: package name; app id (a lower-case first letter, then letters and digits; it is the permission area
and cannot change after the first boot); display name; one-line description; database schema name (usually the
app id); email `from` address; the first admin's email (`init.admin.email`).

**Prompt**

```text
This repository is a fresh copy of the ExolUX template. Turn it into my app by following "Starting a new app from this template" in .cursor/rules/project.mdc, steps 1 to 4: package name <exol-ux-name>; app id <appId>; display name <App Name>; description "<one line>"; database schema <schema>; email from address <noreply-name-notification@exol.com>; first admin email <email>. Keep the Datalake configuration as it is. Leave the per-deployment CHANGE_ME values in env.example.txt and tell me which remain. Do not create deployment files. Run pnpm test --run and keep going until the placeholder test and the app-id test pass.
```

**Sample**

```text
This repository is a fresh copy of the ExolUX template. Turn it into my app by following "Starting a new app from this template" in .cursor/rules/project.mdc, steps 1 to 4: package name exol-ux-sample; app id sample; display name ExolUX Sample; description "Sample ExolUX app: inbound shipments"; database schema sample; email from address noreply-sample-notification@exol.com. Keep the Datalake configuration as it is. Leave the per-deployment CHANGE_ME values in env.example.txt and tell me which remain. Do not create deployment files. Run pnpm test --run and keep going until the placeholder test and the app-id test pass.
```

It changed 8 files: `package.json`, `src/lib/common/app-id.ts`, `src/lib/common/ui-constants.ts`,
`config/default.yml`, `migrations/20261118_permission_grants_assistant.sql`, `env.example.txt`, `Dockerfile`,
`README.md`.

**Done when**: `pnpm test --run` passes, with `src/test/template-placeholder.test.ts` and `src/test/app-id.test.ts`
no longer skipped; `pnpm typecheck` passes; you have listed the `CHANGE_ME` values that remain in
`env.example.txt` (they stay: they differ per deployment).

**Commit**: "Rename the app: `<name>`, app id and schema '`<schema>`'". For "my own app", include
`docs/first-app-brief.md`.

**Gotchas**

- The placeholder test fails on any line that holds the placeholder word, comments included: the grants
  migration's header comment, the `Dockerfile` build line, the README. Reword the comment; do not just swap the
  word where the sentence then makes no sense.
- Editing `migrations/20261118_permission_grants_assistant.sql` is right here and only here: no database has
  applied it yet. After the first boot it can never change.
- No test catches the email `from` address, `init.admin.email`, the sidebar team name (`appPortal.ts`) or the
  permission area title (`permissions.ts`). Step 4 of the checklist lists them.
- `README.md`, `AGENTS.md` and the intro of `project.mdc` still describe the template after this step. That is
  expected: step 14 rewrites them.
- Nothing in this step needs a database. Do not start the app.

---

## Step 3. First boot on a local database

**Goal**: a local Postgres with the app's schema, a `.env`, and a first sign-in. The database part is done by
hand on purpose: no migration creates a schema or an extension, here or in any environment.

**Ask for**: a container name (`<app>-pg`) and a free local port (the sample used 5475; never 15432 or 25432,
which `pnpm dev` treats as tunnel ports). Docker must be running.

**By hand first** (run the commands for the developer if they agree; generate the passwords, write them straight
into `.env`, never show them):

```bash
docker run -d --name <app>-pg -e POSTGRES_PASSWORD=<db password> -e POSTGRES_DB=app \
  -p 127.0.0.1:<port>:5432 pgvector/pgvector:pg17
docker exec <app>-pg psql -U postgres -d app -c "CREATE SCHEMA <schema>" \
  -c "CREATE EXTENSION IF NOT EXISTS vector"
```

`.env` in the new repository (gitignored). Variable names are from `env.example.txt`:

```text
DB_HOST=127.0.0.1
DB_PORT=<port>
DB_NAME=app
DB_USER=postgres
DB_PASSWORD=<db password>
DB_SSLMODE=disable
DB_SEARCH_PATH=<schema>,public
DEV_TUNNEL=0
APP_SECRET=<openssl rand -base64 32>
WAYVO_INIT_ADMIN_PASSWORD=<a password for the first admin>
APP_URL=http://localhost:3000
AUTH_TRUST_HOST=true
GOOGLE_CLOUD_PROJECT=<the development GCP project>
KB_BUCKET=<bucket>
S3_BUCKET=<bucket>
```

`GOOGLE_CLOUD_PROJECT` must be set: `config/default.yml` has `storage.provider: gcs`, and boot refuses it without
a project. Ask the developer for the project and bucket names their team uses for development; take the rest of
the block from `env.example.txt`.

**Prompt**

```text
This app does not read the Datalake yet. Comment out the databases.datalake block in config/default.yml with a note that phase 2 turns it back on, then start the app with pnpm dev, wait for the migrations to finish, and tell me how to sign in as the first admin.
```

**Sample**: the same prompt. Sign in with the user name `admin` and the password in `WAYVO_INIT_ADMIN_PASSWORD`.

**Done when**: the dev server log shows the migrations finished; the sign-in page loads; the developer has signed
in as `admin` and sees the template's home page; the tables are in the app's schema:

```bash
docker exec <app>-pg psql -U postgres -d app -c \
  "SELECT schemaname, count(*) FROM pg_tables WHERE schemaname IN ('<schema>', 'public') GROUP BY 1"
```

Core's `wv_*` and `cc_*` tables must be under `<schema>`, none under `public`.

**Commit**: "First boot: Datalake off until phase 2" (`config/default.yml` only; `.env` is never committed).

**Gotchas**

- With the `databases.datalake` block on and no `DATALAKE_DB_*` values, boot stops with "host is required when
  url is not set → at databases.datalake". Phase 1 comments the block out; phase 2 puts it back.
- The first boot on an empty database creates the `admin` user with the password `WAYVO_INIT_ADMIN_PASSWORD`
  holds at that moment, and stops if it is not set. The user name is `admin`, not the email.
- Boot and `pnpm migrate` refuse a `DB_SEARCH_PATH` whose first schema does not exist. If you see that, the
  `CREATE SCHEMA` was skipped or `.env` names another schema.
- `DEV_TUNNEL=0` keeps `pnpm dev` from opening the SSH tunnel to the QA databases.
- `pnpm dev` listens on the port `APP_URL` names (3000 above) and fails if it is busy. For another port, change
  `APP_URL` (and `PORT`, if set) to it: when a local `APP_URL` and the dev port differ, `pnpm dev` stops before
  starting anything, because sign-in redirects would point at the wrong port. `DEV_CHECK_APP_URL=0` skips the check.
- Starting the dev server applies every pending migration to the database `.env` names. That is why the rules in
  `SKILL.md` check the host first.
- Natural-language search and the assistant do not work yet: they need an AI model provider and wayvo-rs, which
  are phase 3. The search box says it is not available; filters work.

---

## Step 4. Tables and sample data

**Goal**: one migration that creates the app's tables and, for a learning app, seeds rows to look at.

**Ask for**: each table's name and columns (name, SQL type, nullable or not, unique keys, allowed values), how
the child table refers to its parent, and whether to seed data (how many rows, over which values, which dates).

**Prompt**

```text
Add a migration that creates <N> tables for <things> and seeds sample data.
- <table>: id (uuid primary key), <column (type, constraint)>, …, plus the standard audit columns this codebase uses.
- <child_table>: id (uuid primary key), <parent>_id (references <table>, cascade delete), <columns>, plus the audit columns. Unique on (<parent>_id, <line column>).
Seed about <N> rows spread over <the values>, with dates relative to the current date, and <child rows per parent>. Make the seed safe to re-run. Create the file with the migrate script, then run the migration on my local database and show me the row counts.
```

**Sample**

```text
Add a migration that creates two tables for inbound shipments and seeds sample data.
- inbound_shipment: id (uuid primary key), shipment_number (unique, like ASN-100234), po_number, partner_name, facility, carrier, status (one of Scheduled, In Transit, Arrived, Receiving, Completed, Cancelled), expected_arrival (date), appointment_at (timestamptz, nullable), expected_quantity, received_quantity, notes (nullable), plus the standard audit columns this codebase uses.
- inbound_shipment_line: id (uuid primary key), shipment_id (references inbound_shipment, cascade delete), line_number, sku, description, uom, expected_quantity, received_quantity, plus the audit columns. Unique on (shipment_id, line_number).
Seed about 40 shipments spread over the statuses, 6 partners, 4 facilities and 5 carriers, with dates relative to the current date (some in the past week, some today, some in the next two weeks), and 2 to 5 lines each whose quantities add up to the header's. Make the seed safe to re-run. Create the file with the migrate script, then run the migration on my local database and show me the row counts.
```

Result: `migrations/<date>_inbound_shipments.sql`; 40 shipments and 140 lines.

**The shape of an app table** (from the sample's migration):

```sql
CREATE TABLE IF NOT EXISTS inbound_shipment (
  id                uuid         PRIMARY KEY DEFAULT gen_random_uuid(),
  shipment_number   varchar(40)  NOT NULL,
  -- …
  created_at        timestamptz  NOT NULL DEFAULT now(),
  created_by        varchar(128) NOT NULL,
  updated_at        timestamptz  NOT NULL DEFAULT now(),
  updated_by        varchar(128) NOT NULL,
  CONSTRAINT inbound_shipment_number_uk UNIQUE (shipment_number)
);
```

No schema prefix: the table lands in the first schema `DB_SEARCH_PATH` names. Allowed values are a `CHECK`
constraint. The seed is `INSERT … SELECT … FROM generate_series(…) … ON CONFLICT (…) DO NOTHING`.

**Done when**: the file was created by `pnpm exec tsx scripts/migrate add <name>`, `pnpm migrate` applied it, and
you have read the counts back with SQL and checked the seed's own claims (in the sample: 40 and 140, every
status present, each header's quantities equal to the sum of its lines).

**Commit**: "Migration: `<tables>` with sample data".

**Gotchas**

- `migrate add` writes a file with a header only, and the next `pnpm dev` start or `pnpm migrate` applies
  whatever is in it. An applied file can never be edited. Draft the SQL first, then create the file and fill it
  in one go. Stop the dev server while you do. The runner warns when it has applied a file that holds comments
  only ("has no SQL statements (comments only) and is now recorded as applied"): the SQL then goes in a new
  migration.
- The script dates the file in UTC, so in a US evening the name carries tomorrow's date. Let the script name
  every file: a file named by hand with the local date can sort before one already applied, and `pnpm migrate`
  refuses that.
- The four audit columns are exactly as above. The DataSource fills them on every write; the SQL defaults only
  serve the seed, which must still give `created_by` and `updated_by` (the sample used the literal `'seed'`).
- A migration runs in every environment. For a real app, ask whether sample rows should exist in QA and
  production; usually they should not, and the seed is left out.
- The sample's tables have no `app_id` column: the schema is the app's own.
- `pnpm migrate` runs without `NODE_ENV` and says so ("NODE_ENV is not set, so no ./config/<NODE_ENV>.yml is
  merged … Using only default config."). That line is expected.

---

## Step 5. Permissions

**Goal**: the permissions the pages and DataSources will require, and the migration that grants them to roles.

**Ask for**: the category title, the resource name (camelCase: it becomes `P.<resource>`), the actions (the
sample used `view`, `edit`, `export`), and which roles hold them by default.

**Prompt**

```text
Add permissions for <things> to src/lib/common/permissions.ts: a new category "<Category>" with one resource, <things>, and <three> permissions: <view, edit and export>. Admins and app admins get all of them by default. Then generate the grants migration with `pnpm wayvo grants:new` and run it on my local database, and show me the grants that are now in the database.
```

**Sample**

```text
Add permissions for inbound shipments to src/lib/common/permissions.ts: a new category "Inbound" with one resource, inbound shipments, and three permissions: view, edit and export. Admins and app admins get all three by default. Then generate the grants migration with `pnpm wayvo grants:new` and run it on my local database, and show me the grants that are now in the database.
```

Result, in `permissions.ts` (excerpt):

```ts
inbound: {
  title: 'Inbound',
  resources: {
    inboundShipments: {
      title: 'Inbound shipments',
      defaultRoles: [CORE_ROLES.admin, CORE_ROLES.app_admin],
      permissions: {
        view: { title: 'View inbound shipments', description: '…' },
        edit: { title: 'Edit inbound shipments', description: '…', implies: ['inboundShipments.view'] },
        export: { title: 'Export inbound shipments', description: '…', implies: ['inboundShipments.view'] },
      },
    },
  },
},
```

and `migrations/<date>_permission_grants.sql`, one `INSERT … SELECT` per permission. The rule is
`permissions-pattern.mdc` ("Roles and grants").

**How**: `pnpm wayvo grants:new` is a dry run. Read what it would write, then `pnpm wayvo grants:new --write`,
then `pnpm migrate`. Show the grants:

```bash
docker exec <app>-pg psql -U postgres -d app -c \
  "SELECT role_code, permission_key FROM <schema>.wv_role_permissions WHERE app_id = '<appId>' ORDER BY 2, 1"
```

**Done when**: the keys read `<appId>.<resource>.<action>`; the query shows one row per permission and role (the
sample: 3 keys × 2 roles, beside any the assistant grants wrote); `pnpm typecheck` and `pnpm test --run` pass.

**Commit**: "Permissions: `<things>` view, edit, export, with grants" (`permissions.ts` and the new migration).

**Gotchas**

- Use `pnpm wayvo`, this app's script (`scripts/wayvo.ts`), never `pnpm exec wayvo`, which skips it.
- `grants:new` reads the migration files, not the database. It refuses to write when it cannot parse an earlier
  grant statement; keep every hand-written grant in its shape.
- It only adds grants. Removing a default later is a hand-written migration.
- `export` implies nothing by itself: write `implies: ['<resource>.view']` on it, as the excerpt does. `manage`
  is the shared rule's convention, not a requirement; a resource that separates the writes uses `edit`
  (`permissions-pattern.mdc`).
- Grant only the app's own keys. A `core.*` key granted to a core role (`app_admin`) from an app migration has
  no effect, and `grants:new` prints a note when a migration holds such a grant.
- Never write the grants file by hand to save a step: the next `grants:new` must be able to read it back.

---

## Step 6. DataSources

**Goal**: one DataSource per table, registered, with a test each. There is no generator: you write four things
by hand from the table's columns, following `.cursor/rules/datasource-pattern.mdc` (attribute types, default
values, "The table behind a DataSource", the free-text search attribute).

**Ask for**: the module name (a folder), each DataSource's id (PascalCase, singular), which permission guards
read, write and export, how a child row finds its parent, and which columns the free-text search covers.

**Prompt**

```text
Create DataSources for the tables <table> and <child_table> (they are in my database already; read their columns from the database or from the migration). Put them in a module called <module>. <Things>: read needs P.<resource>.view, writes need P.<resource>.edit, export needs P.<resource>.export. <Child rows>: same permissions; a <child> belongs to a <parent> through <parent>_id. Add a searchText-style attribute on <things> that I can use for one free-text search across <columns>. Register both DataSources so the app serves them, and add a test for each definition.
```

**Sample**

```text
Create DataSources for the two tables inbound_shipment and inbound_shipment_line (they are in my database already; read their columns from the database or from the migration). Put them in a module called inbound. Shipments: read needs P.inboundShipments.view, writes need P.inboundShipments.edit, export needs P.inboundShipments.export. Lines: same permissions; a line belongs to a shipment through shipment_id. Add a searchText-style attribute on shipments that I can use for one free-text search across shipment number, PO number, partner, facility and carrier. Register both DataSources so the app serves them, and add a test for each definition.
```

**The four things to write** (sample paths):

1. The row type: `src/lib/common/ds/types/inbound/InboundShipment.ts`. camelCase fields; a nullable column is
   `field?: T | null`; a `date` is a `YYYY-MM-DD` string; a value list is a `const` array and its union type.
2. The definition: `src/lib/server/ds/defs/inbound/InboundShipmentDS.ts`.
3. The module map: `src/lib/server/ds/defs/inbound/index.ts`
   (`export const InboundDataSources = { InboundShipment: InboundShipmentDS, … }`).
4. The registry: spread the map into `DataSources` in `src/lib/server/ds/defs/index.ts`.

The definition's frame:

```ts
export const InboundShipmentDS: DataSource<InboundShipment> = {
  ...DefaultDataSource,
  id: 'InboundShipment',
  tableName: 'inbound_shipment',
  description: 'One row per inbound shipment …',
  attributes: [ /* one per column, then the calculated ones */ ],
  access: accessSpec({
    read: P.inboundShipments.view,
    write: P.inboundShipments.edit,
    export: P.inboundShipments.export,
  }),
};
```

One attribute per column. How the sample mapped SQL to attributes:

| Column | Attribute |
|---|---|
| `id uuid` primary key | `type: 'UUID', primary: true, optional: false, defaultValue: 'UUID'` |
| `varchar(n) NOT NULL` | `type: 'Text', maxLength: n, optional: false` |
| `text` (nullable) | `type: 'Text'` |
| `date NOT NULL` | `type: 'Date', excludeTime: true, optional: false` |
| `timestamptz` (nullable) | `type: 'Date'` |
| `integer NOT NULL DEFAULT 0` | `type: 'Number', min: 0, optional: false, defaultValue: '0'` |
| a default value | `defaultValue: 'Scheduled'` (a string) |
| the four audit columns | codes `createdAt`, `createdBy`, `updatedAt`, `updatedBy`, with `description: WhoColumnDescriptions.<code>` |

Every attribute starts with `...DefaultAttribute` and has `code`, `name`, `column` and a `description` written
for someone who has never seen the table.

The free-text search attribute:

```ts
{
  ...DefaultAttribute,
  code: 'searchText',
  name: 'Search',
  type: 'Text',
  column: "concat_ws(' ', x.shipment_number, x.po_number, x.partner_name, x.facility, x.carrier)",
  calculated: true,
  insert: false, update: false, select: false, export: false, audit: false,
  description: 'Filter-only text for one free-text search …',
},
```

`x` is the alias core gives the DataSource's table. Filter it with
`{ searchText: { like: 'hunt', ignoreCase: true } }`.

The child's link to its parent, in `InboundShipmentLineDS`:

```ts
joins: [{ alias: 'shp', tableName: 'inbound_shipment', joinType: 'INNER', on: 'shp.id = x.shipment_id' }],
// …and a read-only attribute from the join:
{ ...DefaultAttribute, code: 'shipmentNumber', type: 'Text', column: 'shp.shipment_number', joinAlias: 'shp',
  calculated: true, insert: false, update: false, audit: false, name: 'Shipment Number', description: '…' },
```

A page reads a shipment's lines with `match: { shipmentId }`.

**Tests**: `src/lib/server/ds/defs/<module>/__tests__/<name>-ds.test.ts`, one per definition: the id, the table,
`readOnly`, the registry entry, one attribute of the right type and `optional` per column, the access spec, and
the search attribute's flags. Each test file starts with the mock `testing-pattern.mdc` gives ("Testing a
DataSource definition"):

```ts
vi.mock('@wayvo-ai/core/ds', () => import('@wayvo-ai/core/common'));
```

Everything a definition spreads (`DefaultDataSource`, `DefaultAttribute`, `WhoColumnDescriptions`, `accessSpec`)
is also exported from `@wayvo-ai/core/common`, which loads under Vitest.

**Done when**: `pnpm typecheck` passes; the two definition tests pass; `pnpm test --run` passes. Nothing reads
the DataSources in a browser until step 8.

**Commit**: "DataSources: `<A>` and `<B>`".

**Gotchas**

- `@wayvo-ai/core/ds` does not load in Vitest's `unit` project (its engines import `server-only`), and every
  definition imports it: hence the mock above. Do not copy a stub of core's defaults into the app, and never
  `importOriginal` a server barrel there: it loads the real one and fails the same way.
- A test that imports the registry loads every definition. Once one of them imports `@wayvo-ai/core/server`
  (step 12 does), every such test also needs `vi.mock('@wayvo-ai/core/server', () => ({ … }))`, a factory that
  lists the names the definitions use.
- `tableName` is quoted by core: never put a schema in it.
- A SQL `date` needs `excludeTime: true`, or it is shown and filtered as an instant.
- `ignoreCase` is part of the filter. Without it `like` is case-sensitive.
- There is no way to query a DataSource from the command line without a signed-in browser session. The tests and
  the typecheck are this step's proof; the list page is the real read.

---

## Step 7. Navigation

**Goal**: a menu entry behind the view permission that opens an empty page, so the route, the access check and
the sidebar are proven before the page has content.

**Ask for**: the sidebar's app name, the section label, the group title and path, the page title and path, the
icons (lucide names), and the permission.

**Prompt**

```text
Set up the app's navigation in src/components/sidebar/modules/appPortal.ts: name the app "<App Name>" in the sidebar, keep Home, and add a module group "<Group>" with one page entry "<Page>" at /<group>/<page> that requires P.<resource>.view. Create the page at that route as an empty shell for now (PageShell with the title "<Page title>" and a short placeholder), so the menu entry opens something.
```

**Sample**

```text
Set up the app's navigation in src/components/sidebar/modules/appPortal.ts: name the app "ExolUX Sample" in the sidebar, keep Home, and add a module group "Inbound" with one page entry "Shipments" at /inbound/shipments that requires P.inboundShipments.view. Create the page at that route as an empty shell for now (PageShell with the title "Inbound shipments" and a short placeholder), so the menu entry opens something.
```

Result (as it stood after step 9, which renamed the section label):

```ts
modules: [
  {
    title: 'Operations',          // the section label above the group
    modulePath: '',
    pageGroups: [
      {
        title: 'Inbound',
        groupPath: '/inbound',
        icon: 'Inbox',
        isExpanded: true,
        pages: [{ title: 'Shipments', pagePath: '/shipments', icon: 'Package', requires: P.inboundShipments.view }],
      },
    ],
  },
],
```

and `src/app/(secure)/(app)/inbound/shipments/page.tsx`:

```tsx
'use client';

import { PageShell } from '@wayvo-ai/core/ui/components';
import dynamic from 'next/dynamic';

const PageContent = dynamic(() => import('./page-content'), { ssr: false });

export default function InboundShipmentsPage() {
  return (
    <PageShell title="Inbound shipments" noPadding mustBeTabletOrDesktop={false}>
      <PageContent />
    </PageShell>
  );
}
```

The shape of `appPortal.ts` and how a URL is composed are in `.cursor/rules/navigation-pattern.mdc`.

**Done when**: in the browser, signed in as `admin`, the sidebar shows the app name, the group and the entry, and
the entry opens the page. Screenshot at 1440 × 900 and 390 × 844 (on a phone the sidebar is a drawer).

**Commit**: "Navigation: `<Group>` group with a `<Page>` page shell".

**Gotchas**

- A module page's URL is `modulePath` + `groupPath` + `pagePath`; `teamPath` is not part of it (only a
  `oneLevelNav` entry's URL starts with `teamPath`). With `modulePath` empty, `/inbound` + `/shipments` is the
  route; the page folder must match it.
- `module.title` renders as a section label above the group. Give it a real name now (the sample left it
  "ExolUX" and renamed it to "Operations" two steps later).
- A page that is not in the navigation fails `checkPageAccess`, whatever its file says.
- Without `mustBeTabletOrDesktop={false}` core's `PageShell` does not show the page on a phone.
- `page.tsx` only wraps: the content is a `page-content.tsx` loaded with `dynamic(..., { ssr: false })`
  (`page-pattern.mdc`).

---

## Step 8. List page

**Goal**: the table, with add and edit in a side sheet. No smart search and no export yet: each is its own step.

**Ask for**: the columns in order and how each shows (text, date format, number, status badge, anything custom),
the default sort, the form's fields, and what a new row starts with.

**Prompt**

```text
Build the <Things> list page at /<group>/<page> on the <DataSourceId> DataSource: a store hook, table columns, and core's PageLayoutTemplate. Columns: <columns, with how special ones show>. Default sort: <attribute> <ascending|descending>. Users with P.<resource>.edit can add and edit a <thing> in the side sheet form (<fields>); others see it read-only. No smart search yet, no export yet.
```

**Sample**

```text
Build the Inbound shipments list page at /inbound/shipments on the InboundShipment DataSource: a store hook, table columns, and core's PageLayoutTemplate. Columns: shipment number, PO number, partner, facility, carrier, status as a coloured badge, expected arrival, appointment, expected and received quantity with a small received-of-expected progress indicator. Default sort: expected arrival ascending. Users with P.inboundShipments.edit can add and edit a shipment in the side sheet form (shipment number, PO, partner, facility, carrier, status, expected arrival, appointment, quantities, notes); others see it read-only. No smart search yet, no export yet.
```

Result, under `src/app/(secure)/(app)/inbound/shipments/`: `hooks/use-store.ts`, `hooks/use-table-columns.tsx`,
`components/shipment-form.tsx`, `lib/status.ts`, `lib/receipt.ts` (with a test) and `page-content.tsx`:

```tsx
<PageLayoutTemplate
  title="Inbound shipments"
  subTitle="Shipments partners are sending to our facilities"
  icon={<Truck className="size-12 text-muted-foreground" />}
  store={store}
  smartSearchColumns={NO_SMART_SEARCH}
  hideFilters
  tableColumns={tableColumns}
  pageId={INBOUND_SHIPMENTS_PAGE}
  itemId="id"
  editForm={<ShipmentForm store={store} />}
  editFormLayout="sheet"
  rowClickToEdit
  getDefaultRow={newShipment}
  addNewButtonText="Add shipment"
/>
```

The store hook:

```ts
export function useInboundShipmentListStore() {
  return useStore<InboundShipment>({
    datasourceId: 'InboundShipment',
    page: INBOUND_SHIPMENTS_PAGE,
    alias: 'inbound-shipments-list',
    limit: 50,
    includeCount: true,
    autoQuery: true,
    sort: { expectedArrival: 1 },
  });
}
```

(Step 9 changes `autoQuery` to `false`, because the page's bootstrap then issues the first read.)

**Done when**: in the browser the table shows the rows in the default order and its count equals
`SELECT count(*)` on the table; a row click opens the sheet; as `admin`, an edit saves and a new row can be
added (then delete or keep it, and say which); both screenshots are readable, with no column cut off at 1440 and
a usable table at 390.

**Commit**: "`<Things>` list page".

**Gotchas**

- A list with no smart search needs `hideFilters`, or an empty filter bar shows.
- `rowClickToEdit` defaults to `false`.
- Core's edit sheet owns Save and Cancel. The form component renders fields only; do not add a Save button to it.
  Delete shows in the sheet only when the page passes `allowDelete`.
- Who may add and edit is the DataSource's `access`. Without the permission core disables Add and opens the sheet
  read-only, naming the permission. Do not build a second check for it.
- `getDefaultRow` should return `Partial<Row>` explicitly, or TypeScript widens a status literal to `string`.
- A date-and-time field is `DateInputField` with `showTime`; a table cell's format is `DataTableCell`'s
  `dateFormat` (the sample: `"MMM d, yyyy"` and `"MMM d, h:mm a"`).
- A Number cell prints the raw value (`6624`), which is right for an id. For a quantity pass
  `fractionDigits={0}` (`6,624`) (`table-columns-pattern.mdc`, "Formatting and widths").
- A select bound to a fixed value list takes `{ value, label }` options; read core's `SelectInput` props in
  `node_modules/@wayvo-ai/core/src` rather than trusting an example.
- Give every column a `size` and add them up against 1440 minus the sidebar: the default widths overflow.
- The file is `hooks/use-table-columns.tsx` (`.tsx`: the cells are JSX).
- A custom progress bar needs `role="progressbar"` with `aria-valuenow`, `aria-valuemin` and `aria-valuemax`.

---

## Step 9. Smart search

**Goal**: one free-text filter, a filter per useful column, saved views, and a default filter that does not
override a user's own default saved view.

**Ask for**: which columns get a filter and of what kind (fixed values, values from the data, date, flag), the
free-text attribute, and the default filter.

**Prompt**

```text
Add smart search to the <Things> list: one free-text search over <columns> (the searchText attribute), plus filters for <columns>. Turn on natural-language search and saved views. Default filter when the page first opens: <filter>, applied so it does not override a user's own default saved view.
```

**Sample**

```text
Add smart search to the Inbound shipments list: one free-text search over shipment number, PO, partner, facility and carrier (the searchText attribute), plus filters for status, partner, facility, carrier and expected arrival (date). Turn on natural-language search and saved views. Default filter when the page first opens: expected arrival this week, applied so it does not override a user's own default saved view. Also rename the sidebar section label that currently reads "ExolUX" above the Inbound group to "Operations".
```

Result: `hooks/use-smart-search-columns.ts`, `hooks/use-filter-options.ts`, `lib/filters.ts` (with a test), and
in `page-content.tsx`:

```tsx
const ready = useListBootstrap({
  store,
  pageId: INBOUND_SHIPMENTS_PAGE,
  itemId: INBOUND_SHIPMENTS_ITEM,
  defaultFilters: defaultShipmentFilters,
});
const [filters] = useStoreFilters(store);
const filtersKey = JSON.stringify(filters ?? []);
useEffect(() => {
  if (ready) void store.executeQuery();
}, [ready, store, filtersKey]);
```

`useListBootstrap` is in the template (`src/app/(secure)/(app)/_shared/hooks/use-list-bootstrap.ts`). The default
filter is `[{ expectedArrival: { thisweek: now.toISOString() } }]`. The smart-search columns:

```ts
{ key: 'searchText', label: 'Shipment #, PO, partner… contains', type: 'Text', defaultOperator: 'like' },
select('status', 'Status', STATUS_OPTIONS, true),
select('partnerName', 'Partner', options.partnerName),
{ key: 'expectedArrival', label: 'Expected arrival', type: 'Date', defaultOperator: 'thisweek' },
```

Options that come from the data are one grouped read per attribute, on a store of their own:

```ts
store.executeQuery({
  query: { groupBy: [key], limit: 1000 },
  noClear: true,
  force: true,
  handleResponse: (rows) => { /* distinct values of `key` */ },
});
```

**Done when**: the page opens with the default chip, and the row count equals SQL for that filter (for "this
week", weeks start on Sunday, in the session's time zone); typing in the free-text filter narrows the rows;
each select lists the distinct values in the data; a saved view can be saved, set as default, and survives a
reload in place of the page default; screenshots at both sizes.

**Commit**: "Smart search, saved views and a default filter on the `<things>` list".

**Gotchas**

- Core applies a user's default saved view only when the store has no filters as the saved views load. The page
  default must be added after that: this is what `useListBootstrap` does. Set the store's `autoQuery: false`.
- Deactivating a saved view clears the filters without re-querying: hence the effect on `filtersKey` above.
- A side read carries its store's sort, limit and smart-search filters. Run the grouped option reads on a store
  with its own alias, with one new query object per read (core writes into the object).
- `groupBy` takes only selectable attributes: grouping by `searchText` (`select: false`) fails.
- Natural-language search sees only each column's label. Say "contains" in the free-text column's label.
- Filter mode has no bare free-text box: free text is the `searchText` column, picked like any filter.
- Natural-language search is already on for the whole app (`src/app/(secure)/layout.tsx`) and needs an AI model
  provider, which arrives in phase 3. Locally it answers "not available". Verify with filters.
- Relative date operators (`today`, `thisweek`) are resolved on the server; the value only has to be a date.
- The list queries as soon as a filter changes: nobody presses Search. That is `searchOnBlur` on
  `PageLayoutTemplate`, on by default; `searchOnBlur={false}` keeps chips pending until Search is pressed.

---

## Step 10. Peek sheet and export

**Goal**: a row click opens a read-only summary with a link to the full page and, for editors, an Edit button
that turns the same sheet into the form. Plus the Export button.

**Ask for**: the facts the peek shows, how many child rows it previews, and the detail route (built in step 11).

**Prompt**

```text
Change the row click on the <things> list: instead of opening the edit form directly, open a read-only peek sheet with the <thing>'s key facts and its first <child rows>, with an "Open <thing>" link to the full detail page (/<group>/<page>/<id>) and, for users with P.<resource>.edit, an Edit button that switches to the form. Add the Export button to the list for users with P.<resource>.export.
```

**Sample**

```text
Change the row click on the shipments list: instead of opening the edit form directly, open a read-only peek sheet with the shipment's key facts and its first lines, with an "Open shipment" link to the full detail page (/inbound/shipments/<id>) and, for users with P.inboundShipments.edit, an Edit button that switches to the form. Add the Export button to the list for users with P.inboundShipments.export.
```

Result: `components/shipment-sheet.tsx`, `shipment-peek.tsx`, `shipment-lines-preview.tsx`, `lib/sheet-mode.ts`
and `lib/href.ts` (each with a test). The mechanism, in `page-content.tsx`:

```tsx
const [editing, setEditing] = useState(false);
const canEdit = usePermission(P.inboundShipments.edit);
// Without the edit permission core's own reason (it names the permission) is the better one: give none.
const peekReason = canEdit && !editing ? PEEK_REASON : null;
const editReadOnlyReason = useCallback(() => peekReason, [peekReason]);
// …
editForm={<ShipmentSheet store={store} editing={editing} onEdit={startEditing} onClosed={backToPeek} />}
rowClickToEdit
editReadOnlyReason={editReadOnlyReason}
hideSaveWhenReadOnly
showExportButton
exportFilename="inbound-shipments"
```

and in the sheet's content:

```tsx
const row = useCurrentRowSync(store);
useEffect(() => onClosed, [onClosed]);          // core unmounts the content when the sheet closes
if (!row) return null;
if (sheetMode({ status: row._status, editing }) === 'form') return <ShipmentForm store={store} />;
return <ShipmentPeek shipment={row as InboundShipment} onEdit={onEdit} />;
```

`sheetMode` returns `'form'` for a new row (store status `N` or `I`) or when `editing` is true.

**Done when**: a row click shows the peek with the right facts and child rows (compare with SQL) and no Save
button, only Close; Edit switches to the form, Save appears and a save works; closing and clicking another row is a peek again; Add opens the form directly;
Export downloads a file whose row count matches the filtered table; the "Open" link has the right URL (it leads
to a missing page until step 11: say so); screenshots at both sizes with the sheet open.

**Commit**: "Peek sheet on row click, and export".

**Gotchas**

- A `PageLayoutTemplate` row click can only open its edit sheet: there is no navigate-on-click. The peek is that
  sheet, held read-only by `editReadOnlyReason` (a function of the row id that returns a reason or `null`).
  `page-pattern.mdc` describes it ("Peek, then edit, in one sheet").
- `hideSaveWhenReadOnly` leaves Save out while the sheet is read-only, so the peek shows Close only. Without it
  Save stays, disabled, with the reason as its tooltip.
- The sheet's open state is core's. The page only knows peek or form; reset it in the content's unmount cleanup,
  or the next row opens as a form.
- The child preview needs a store of its own (`limit` of a few rows, `includeCount: true` for "5 of 12").
- Who may export is the DataSource's `export` access; core disables the button without it.
- `exportTimeZone={useSessionTimeZone()}` (from `@wayvo-ai/core/headless/table`) adds a local-time column beside
  each timestamp in the export.

---

## Step 11. Detail page

**Goal**: a page for one row at `/<list>/[id]`: header, the form (editable with the edit permission), the child
rows in an embedded table, a way back, and loading and not-found states.

**Ask for**: what the header shows, the child table's columns, and what "not found" should say.

**Prompt**

```text
Build the <thing> detail page at /<group>/<page>/[id]: a header with <facts>; an editable form section for users with P.<resource>.edit (read-only for others); and the <thing>'s <child rows> in an embedded table (<columns>) on the <ChildDataSourceId> DataSource filtered by <parentId>. Include a "Back to <things>" link that returns to the list with the user's filters intact, a loading state, and a not-found state for a bad id. Make sure the page passes the sidebar access check.
```

**Sample**

```text
Build the shipment detail page at /inbound/shipments/[id]: a header with shipment number, status badge, partner, facility, carrier, dates and received-of-expected progress; an editable form section for users with P.inboundShipments.edit (read-only for others); and the shipment's lines in an embedded table (line number, SKU, description, UOM, expected, received) on the InboundShipmentLine DataSource filtered by shipmentId. Include a "Back to shipments" link that returns to the list with the user's filters intact, a loading state, and a not-found state for a bad id. Make sure the page passes the sidebar access check.
```

Result: `[id]/page.tsx`, `[id]/page-content.tsx`, `components/detail/shipment-header.tsx`,
`shipment-detail-form.tsx`, `shipment-lines-table.tsx`. The parts that matter:

```tsx
// [id]/page.tsx: params is a promise in this Next.js
const { id } = use(params);

// [id]/page-content.tsx
const status = useKeyedQuery(store, id, { match: { id } });   // 'loading' | 'done' | 'failed'
const current = useCurrentRowSync(store);
const row = current?.id === id ? current : undefined;

// the lines: pinned to the shipment for every query the table runs
usePreQuery(store, (query) => ({ ...query, match: { ...(query.match ?? {}), shipmentId } }));
<div className="flex h-[480px] flex-col md:h-[420px]">
  <PageLayoutTemplate header={false} embedded store={store} tableColumns={columns}
    enableNaturalLanguageSearch={false} /* … */ />
</div>
```

`useKeyedQuery` is in the template (`_shared/hooks/use-keyed-query.ts`).

**Done when**: the detail page opens from the peek's link; the header, form and lines match SQL for that id; an
edit saves; a well-formed id that does not exist and a malformed id both show "not found", not an error; "Back"
returns to the list with its chips still set; signed in without the edit permission the fields and Save are
disabled (if no such user exists locally, say that this was not checked in the browser); screenshots at both
sizes.

**Commit**: "`<Thing>` detail page with `<child rows>`".

**Gotchas**

- No sidebar entry is needed: `checkPageAccess` matches by path segment, so the list's entry covers
  `/<list>/<id>`. Do not add a hidden entry.
- A store keeps the previous id's row while the next loads, and after a failed load. Decide what to show from
  the status of this id's own query (`useKeyedQuery`), and check `current.id === id`
  (`multi-tab-detail-page-pattern.mdc` gives the reason).
- A malformed id makes the server answer with an error, not "no rows". Test the id's shape first and show
  "not found" without asking.
- Outside core's sheet nothing disables the fields for a user without the edit permission. Pass
  `requires={P.<resource>.edit}` to each field and to Save; each disables itself with the permission as its
  tooltip. To make a whole form read-only for another reason, wrap it in `FieldsDisabledProvider` (from
  `@wayvo-ai/core/ui/components`).
- On this page the page owns Save and Discard (`store.save({ feedback })`, `store.resetStore()`).
- A `PageLayoutTemplate` inside a page takes `header={false}` and `embedded`, in a container with a definite
  height. `embedded` keeps the filters, the table and the footer inside that container at every width; without
  it, on a phone, the template scrolls as a whole page and pushes its footer out of the box.
- The back link is a plain client-side link. The list's store outlives its page, so the filters are still there.
- `multi-tab-detail-page-pattern.mdc` describes a tabbed layout; this page has no tabs, on purpose.

---

## Step 12. KPI cards

**Goal**: cards above the table that count the rows by one dimension, follow the search, and filter the table
when clicked.

**Ask for**: the cards (which values of which attribute, plus any computed one such as "past due") and the rule
for each computed card.

**Prompt**

```text
Add KPI cards above the <things> list: <cards, with the rule for any computed one>. The counts follow the list's smart-search filters but not the card's own dimension (faceted), so the cards always show the split of what the user searched for. Clicking a card filters the table to it; clicking it again clears it. Show which card is active.
```

**Sample**

```text
Add KPI cards above the shipments list: Scheduled, In transit, Arrived, Receiving, Completed and Past due (expected arrival before today and not Completed or Cancelled). The counts follow the list's smart-search filters but not the card's own dimension (faceted), so the cards always show the split of what the user searched for. Clicking a card filters the table to it; clicking it again clears it. Show which card is active.
```

Result: `components/kpi-cards.tsx`, `hooks/use-kpi-counts.ts`, `lib/kpi.ts`,
`_shared/lib/grouped-read.ts`, a calculated `isPastDue` attribute on the DataSource
(`src/lib/server/ds/defs/inbound/past-due.ts`), and `statsSection={<KpiCards … />}` on the page. One grouped read
gives every card:

```ts
{ filters, groupBy: ['status', 'isPastDue'], aggregate: [{ func: 'Count', code: 'id', intoCode: 'shipmentCount' }], limit: 100 }
```

`filters` are the list's smart-search filters with the Status and Past due chips removed. A card click sets or
removes one ordinary chip (`store.setSmartSearchFilters(toggleCard(store.smartSearchFilters(), card))`), so the
filter is visible in the bar and can be removed there too. The computed flag:

```ts
export const PAST_DUE_SQL = "(x.expected_arrival < CURRENT_DATE AND x.status NOT IN ('Completed', 'Cancelled'))";
// in the DataSource:
preQuery2: ({ sql, params, session }) => withTodayParam({ sql, params, today: inboundToday(session) }),
```

`withTodayParam` replaces every `CURRENT_DATE` in the generated statement with one bound parameter (`$n::date`)
holding today in the session's time zone, and returns the statement untouched when it has none.

**Done when**: with no card on, each card's count equals SQL for the list's current filters; clicking a card
adds a chip, lights the card, and the table's row count equals the card's number; the other cards' counts do not
change; clicking again clears it; changing the search changes the counts; after an edit that moves a row to
another status the cards update; screenshots at both sizes.

**Commit**: "KPI cards on the `<things>` list".

**Gotchas**

- Count on a store of its own (its own alias, `autoQuery: false`): a side read on the list's store would carry
  the list's sort, limit and filters.
- `executeQuery` resolves normally when the server fails. Pass an `outcome` box and treat a failure as "no
  number": show a dash, never a zero.
- `CURRENT_DATE` is the database's day. The local database runs in UTC, so for part of every day it is already
  tomorrow there. Bind the user's day instead, as above. Postgres refuses a parameter no placeholder uses, so
  leave statements without the marker alone.
- A false Boolean filter is `{ istrue: false }`; there is no `isfalse`.
- The DataSource now imports `getSessionTimeZone` from `@wayvo-ai/core/server`, which does not load under Vitest:
  add `vi.mock('@wayvo-ai/core/server', () => ({ getSessionTimeZone: () => undefined }))` to every test that
  imports the definition or the registry (a factory, never `importOriginal`).
- Turn off the column header filters (`disableHeaderFilters`): they are not smart-search filters, so the cards
  could not follow them.
- Tall cards above a table can leave it no height on a short window. Pass `classNames={SCROLLING_LIST_LAYOUT}`
  (`_shared/lib/scrolling-list-layout.ts`, in the template).
- Re-read the counts after a save: an edit can move a row to another card.

---

## Step 13. Overview page

**Goal**: a dashboard that becomes the app's landing page: every section from one server action, every number a
link into the list filtered to what it counts.

**Ask for**: the sections and the exact rule of each number (which statuses count as "open", which dates), and
whether it replaces the template's home page.

**Prompt**

```text
Build a <Module> overview page at /<group>/overview and make it the app's landing page instead of the template's home page: a header with today's date; a KPI row (<numbers>); <sections>. One server action returns all of it in one call. Every number links into the <things> list pre-filtered to what it counts. Add the page to the sidebar above <Page> with P.<resource>.view.
```

**Sample**

```text
Build an Inbound overview page at /inbound/overview and make it the app's landing page instead of the template's home page: a header with today's date; a KPI row (open shipments, arriving today, arriving in the next 7 days, past due, units expected this week, received percentage this week); a pipeline by status; arrivals for the next 7 days by day; top partners by open shipments; and the ten most recently updated shipments. One server action returns all of it in one call. Every number links into the shipments list pre-filtered to what it counts. Add the page to the sidebar above Shipments with P.inboundShipments.view.
```

Result: `src/lib/server/actions/inbound/overview.ts` and `index.ts`, `src/lib/common/inbound-overview.ts`,
`src/lib/server/inbound/today.ts`, the page under `inbound/overview/`, `shipments/lib/list-link.ts` and
`hooks/use-list-link.ts`, `src/lib/common/landing.ts`. The action:

```ts
export const INBOUND_ACTIONS = [
  defineAction({
    name: 'getInboundOverview',
    description: 'Inbound overview: open shipments, arrivals today …',
    requires: P.inboundShipments.view,
    input: z.tuple([]),
    handler: getInboundOverview,
  }),
] as const;
```

spread into `APP_ACTIONS` in `src/lib/server/actions/index.ts`, and read on the page with
`useQueryWithOptions('getInboundOverview', { staleTime: 60_000, refetchOnWindowFocus: true })` from
`@wayvo-ai/core/client`.

The landing page, in three places:

```ts
// src/lib/common/landing.ts
export const LANDING_PATH = '/inbound/overview';
// src/app/page.tsx
redirect(LANDING_PATH);
// src/app/(secure)/layout.tsx
const homeHref = () => LANDING_PATH;
```

and `src/app/(secure)/(app)/home/route.ts` replaces the home page with a 307 redirect to `LANDING_PATH`.

A number's link is a one-shot hash param (`/inbound/shipments#show=…`). On the list, `useListLink(store)` runs
before `useListBootstrap`: it sets the store's smart-search filters from the param, then clears the param.

**Done when**: `/` and `/home` land on the overview; the header logo leads there; every number equals SQL written
from the rule in the prompt (check each one); every link opens the list with chips whose row count equals the
number it came from; the sidebar lists the page above the list; screenshots at both sizes.

**Commit**: "`<Module>` overview page, the app's landing page".

**Gotchas**

- A number and the list it links to must state the same rule. Write the action's SQL and the link's filters side
  by side, and test them against the same fixture.
- "Today" is the user's day: take it in the session's time zone (`getSessionTimeZone(session)`, else the
  server's), and pass it to the SQL as a parameter. Never `CURRENT_DATE`.
- A registered action runs through `/api/action` and never carries `'use server'`.
- Smart search has no chip for `beforetime`: hand a date range over as `onorafter` (first day) and `onorbefore`
  (last day).
- The link's effect must be declared before `useListBootstrap`, so its filters are in place when the bootstrap
  decides whether to add the page default or let the user's default saved view apply.
- The landing page sits behind its permission: a user without it gets core's no-access page after sign-in. Say
  so, and ask whether that is acceptable for the app.
- Removing the home page removes the template's "Build it with Claude" prompts. That is intended.
- After a save on the list or the detail page, `invalidateQuery('getInboundOverview')`, or the overview shows old
  numbers until its cache expires.

---

## Step 14. Tests, checks and docs

**Goal**: the tests the testing rules call for, a clean run of every check, and an `AGENTS.md` and `README.md`
that describe this app.

**Ask for**: nothing new. Confirm the app's one-paragraph description.

**Prompt**

```text
Finish phase 1: add the tests the testing rules call for on what we built (action, pure helpers, the key components and hooks as browser tests), run the full checks and fix what they find, and update AGENTS.md and README.md so they describe this app (<App Name>: what it is, its pages, its data) instead of the template.
```

**Sample**

```text
Finish phase 1: add the tests the testing rules call for on what we built (action, pure helpers, the key components and hooks as browser tests), run the full checks and fix what they find, and update AGENTS.md and README.md so they describe this app (ExolUX Sample: what it is, its pages, its data) instead of the template.
```

Result: tests for the action (`src/lib/server/actions/inbound/__tests__/overview.test.ts`), the pure helpers
(`lib/*.test.ts`), the cards, hooks and the overview page (`*.browser.test.tsx`), and
`src/test/landing.test.ts`, which pins the landing page to the navigation and the redirects. `AGENTS.md`,
`README.md` and the first paragraph of `.cursor/rules/project.mdc` rewritten for the app.

**Done when**: `pnpm typecheck && pnpm format && pnpm lint:all && pnpm test --run` passes, and you state the
numbers (test files, tests); `pnpm check:unused` reports nothing the step added; `AGENTS.md` and `README.md` name
the app's pages, tables, DataSources, actions and permissions and no longer call the repository the template;
`git status` is clean after the commit. Tag the result if the developer wants (`phase-1` in the sample).

**Commit**: "Tests, checks and docs for phase 1".

**Gotchas**

- Component and hook tests are `*.browser.test.tsx` and run in Chromium. Run one area with
  `pnpm exec vitest --run --project browser <path>`.
- A browser test that imports a core barrel missing from `optimizeDeps.include` in `vitest.config.ts` can fail
  with "Vite unexpectedly reloaded a test". The sample added `@wayvo-ai/core/headless/table`.
- A mocked `useStore` must return one stable instance, as core does, or effects re-run on every render.
- Test the action with a mocked client and `vi.mock('@wayvo-ai/core/server', () => ({ defineAction: (d) => d, … }))`:
  a factory with every name the module uses, never `importOriginal` (`testing-pattern.mdc`). Call the
  definition's `handler`. Mocks that issue `BEGIN` / `COMMIT` must live under `__tests__/`
  (`src/test/transaction-control.test.ts`).
- DataSource definition tests keep the `vi.mock('@wayvo-ai/core/ds', () => import('@wayvo-ai/core/common'))` of
  step 6.
- Run eslint as `pnpm lint:react-hooks` (part of `pnpm lint:all`).
- `pnpm build` rewrites `src/lib/app-info.js` (`scripts/set-version.js`). Do not commit that change.
- Keep the `@.cursor/rules/…` import lines and the two marked blocks in `AGENTS.md` (core's working practices,
  the Next.js notice) exactly as they are.
- When phase 1 is done, tell the developer what phase 2 will change (`phase-2.md`). Do not start it.
