# Build your first ExolUX app

A walkthrough for a developer new to ExolUX. You build a small, complete app from the template without typing a
page or a DataSource by hand: each step is one prompt you give to Claude Code. You read what it did, look at the
result in the browser, and go on to the next step.

The walkthrough has three phases, all written and proven: every prompt below was run by an agent that had only
the repository and the prompt, one commit per step, and the results quoted are what the sample showed. An AI
model words its answers differently each time, so in phase 3 compare the numbers, not the sentences. A video for
each phase accompanies this document.

The sample was built on `@wayvo-ai/core` 2.18.4. The template now carries 2.18.5, which made a few steps
simpler (a command that fills a domain's embeddings, a peek sheet without a Save button, clearer errors from a
failed model call). Where that changes a step, the prompt below is the one to give today, and a note says what
the sample did. The sample's tags (`phase-1`, `phase-2`, `phase-3`) are as it was built; its `main` uses the
2.18.5 features.

## What you will build

ExolUX Sample, an app for inbound shipments (advance ship notices partners send to the facilities):

- **Inbound overview** (`/inbound/overview`), the landing page: today's date, six KPI tiles, the pipeline by
  status, arrivals for the next 7 days, top partners by open shipments, and the ten most recently updated
  shipments. Every number links into the list, filtered to what it counts.
- **Inbound shipments** (`/inbound/shipments`), the list: smart search with saved views, KPI cards that filter
  the table, a read-only peek sheet that switches to an edit form, add and export.
- **Shipment detail** (`/inbound/shipments/<id>`): a header, the editable form and the shipment's lines.

Behind them: two tables with 40 sample shipments, three permissions (view, edit, export), two DataSources and
one server action. That is phase 1, on a local database.

Phase 2 moves the app's schema to the shared `ux` database and adds one page on Exol's Datalake:

- **Item master** (`/inventory/items`): a read-only list of the items partners keep in the facilities (about
  81,000 on QA), with smart search, saved views, export and a read-only peek sheet.

Phase 3 gives the app its assistant:

- **Command Center** gets a domain, Inbound, that answers questions about the two shipment tables in plain words
  ("How many shipments are past due, and which ones?").
- **Ask AI**, a button on the shipments list and the shipment page, opens the same assistant beside the page. It
  knows the page's filters or the shipment that is open, and on the list it can set the filters and open the Add
  shipment form filled in. It never saves.

You can build the sample exactly as written, or follow the same steps with your own app's names and tables. The
first is the quicker way to learn; the second leaves you with the start of a real app.

## Prerequisites

- Claude Code.
- Node.js 24.13.0 or later and pnpm (`corepack enable`), as in the [README](../../README.md).
- Docker, for the local Postgres in step 3.
- A checkout of this template (`greenbox-software/exol-ux-template`). Installing needs no registry token.
- For the GitHub variant of step 1: the `gh` CLI, signed in, with the right to create a repository in
  `greenbox-software`.
- The name of the development GCP project and bucket your team uses (step 3 puts them in `.env`).
- For phase 2: the [gcloud CLI](https://cloud.google.com/sdk/docs/install), signed in, with access to the QA
  bastion; the app's database user for the shared `ux` database and a read-only user for the Datalake, both from
  your team's vault; and the right to create a schema in `ux`, or someone who will create it for you.
- For phase 3: Rust, installed with [rustup](https://rustup.rs) (it builds the vendored wayvo-rs; the first
  start also downloads about 0.5 GB); `gcloud auth application-default login`; and an AI model key: an
  OpenRouter API key on an account **with credits**. A key without credits is accepted and then every call
  fails. The sample's whole phase 3 check cost about $0.035 (29 model calls).

## How to start

1. Open the template in Claude Code and give it the step 1 prompt below. It creates your app as a new repository
   beside the template.
2. Open the new repository in Claude Code and run the skill: type `/exol-ux-first-app`, or say "walk me through
   building my first ExolUX app".

The skill asks whether you are building the sample or your own app, then leads you through the steps one at a
time. For each step it shows the prompt, does the work, checks it (tests, row counts, and a screenshot in a real
browser at desktop and phone size), shows you what changed, commits, and waits for you. Say "where am I" at any
time, or "do step 7".

You can also work without the skill: paste the prompts below, in order, one per session. The skill adds the
checks and the gotchas each step is known to hit (`.claude/skills/exol-ux-first-app/phase-1.md`, `phase-2.md`
and `phase-3.md`).

A few rules hold throughout:

- A migration never creates a schema. You create it by hand, once, before the first boot.
- Starting the app or running `pnpm migrate` applies pending migrations to whatever database `.env` names. Phase 1
  uses only your local database. From phase 2 on the database is shared: look at which migrations would run, and
  at which database and schema `.env` names, before every start.
- Passwords and keys live in `.env`, which is never committed and never pasted into a prompt. You type them
  there yourself. Claude never asks for a model key, never prints one, and never enters one into an admin page.
- The app id cannot change after the first boot.

## Phase 1: a simple app on a local database

| # | Step | What you ask for | What you get |
|---|---|---|---|
| 1 | Create your app from the template | A copy of the template as a new repository | A new repository with one commit, dependencies installed |
| 2 | Rename the app | Your package name, app id, display name, description and schema | The placeholders replaced; the placeholder and app-id tests pass |
| 3 | First boot on a local database | Datalake off, start the app | A local Postgres with your schema, core's tables in it, and a first sign-in as `admin` |
| 4 | Tables and sample data | Two tables and seed rows | One migration; 40 shipments and 140 lines in the sample |
| 5 | Permissions | View, edit and export for one resource | The permissions and a generated grants migration |
| 6 | DataSources | A DataSource per table, with a free-text search attribute | Types, definitions, registry entries and a test each |
| 7 | Navigation | A sidebar group and an empty page | A menu entry that opens a page shell |
| 8 | List page | A table with columns and a side-sheet form | A working list with add and edit |
| 9 | Smart search | Free text, filters, saved views, a default filter | A filter bar that opens on "this week" |
| 10 | Peek sheet and export | A read-only preview on row click, and Export | Peek, then Edit, in one sheet; an export button |
| 11 | Detail page | One shipment with its lines | A detail page with loading and not-found states |
| 12 | KPI cards | Counts by status and "past due" above the table | Cards that follow the search and filter the table |
| 13 | Overview page | A dashboard as the landing page | One action, one page, every number a link |
| 14 | Tests, checks and docs | Tests, a clean check run, docs for the app | A tested app whose README and AGENTS.md describe it |

### The prompts

These are the prompts that built the sample. To build your own app, replace the sample's names, tables and
fields with yours; the skill does this with you.

**1. Create your app from the template** (in the template)

```text
Create a new app from the ExolUX template. Copy the repository exol-ux-template into a new repository named exol-ux-sample next to it, with a fresh git history: one initial commit that names the template commit it came from. Keep it local for now: do not create a GitHub repository and do not push. Then install the dependencies with pnpm.
```

To put it on GitHub instead, replace the third sentence:

```text
Create a new app from the ExolUX template. Copy the repository exol-ux-template into a new repository named <exol-ux-name> next to it, with a fresh git history: one initial commit that names the template commit it came from. Then create the private GitHub repository greenbox-software/<exol-ux-name>, add it as origin and push main. Ask me to confirm the name and visibility before you create it. Then install the dependencies with pnpm.
```

From here on, work in the new repository.

**2. Rename the app**

```text
This repository is a fresh copy of the ExolUX template. Turn it into my app by following "Starting a new app from this template" in .cursor/rules/project.mdc, steps 1 to 4: package name exol-ux-sample; app id sample; display name ExolUX Sample; description "Sample ExolUX app: inbound shipments"; database schema sample; email from address noreply-sample-notification@exol.com. Keep the Datalake configuration as it is. Leave the per-deployment CHANGE_ME values in env.example.txt and tell me which remain. Do not create deployment files. Run pnpm test --run and keep going until the placeholder test and the app-id test pass.
```

**3. First boot on a local database**

First, by hand (or ask Claude to run it with you): a local Postgres with pgvector, the schema and the extension.

```bash
docker run -d --name exol-ux-sample-pg -e POSTGRES_PASSWORD=<db password> -e POSTGRES_DB=app \
  -p 127.0.0.1:5475:5432 pgvector/pgvector:pg17
docker exec exol-ux-sample-pg psql -U postgres -d app -c "CREATE SCHEMA sample" \
  -c "CREATE EXTENSION IF NOT EXISTS vector"
```

Then `.env` in the new repository (gitignored): `DB_HOST=127.0.0.1`, `DB_PORT=5475`, `DB_NAME=app`,
`DB_USER=postgres`, `DB_PASSWORD`, `DB_SSLMODE=disable`, `DB_SEARCH_PATH=sample,public`, `DEV_TUNNEL=0`,
`APP_SECRET` (`openssl rand -base64 32`), `WAYVO_INIT_ADMIN_PASSWORD` (the first admin's password), and
`GOOGLE_CLOUD_PROJECT`, `KB_BUCKET` and `S3_BUCKET` for your development project. `env.example.txt` lists every
variable.

Then the prompt:

```text
This app does not read the Datalake yet. Comment out the databases.datalake block in config/default.yml with a note that phase 2 turns it back on, then start the app with pnpm dev, wait for the migrations to finish, and tell me how to sign in as the first admin.
```

Sign in with the user name `admin` (not the email) and the password you put in `WAYVO_INIT_ADMIN_PASSWORD`.

**4. Tables and sample data**

```text
Add a migration that creates two tables for inbound shipments and seeds sample data.
- inbound_shipment: id (uuid primary key), shipment_number (unique, like ASN-100234), po_number, partner_name, facility, carrier, status (one of Scheduled, In Transit, Arrived, Receiving, Completed, Cancelled), expected_arrival (date), appointment_at (timestamptz, nullable), expected_quantity, received_quantity, notes (nullable), plus the standard audit columns this codebase uses.
- inbound_shipment_line: id (uuid primary key), shipment_id (references inbound_shipment, cascade delete), line_number, sku, description, uom, expected_quantity, received_quantity, plus the audit columns. Unique on (shipment_id, line_number).
Seed about 40 shipments spread over the statuses, 6 partners, 4 facilities and 5 carriers, with dates relative to the current date (some in the past week, some today, some in the next two weeks), and 2 to 5 lines each whose quantities add up to the header's. Make the seed safe to re-run. Create the file with the migrate script, then run the migration on my local database and show me the row counts.
```

**5. Permissions**

```text
Add permissions for inbound shipments to src/lib/common/permissions.ts: a new category "Inbound" with one resource, inbound shipments, and three permissions: view, edit and export. Admins and app admins get all three by default. Then generate the grants migration with `pnpm wayvo grants:new` and run it on my local database, and show me the grants that are now in the database.
```

**6. DataSources**

```text
Create DataSources for the two tables inbound_shipment and inbound_shipment_line (they are in my database already; read their columns from the database or from the migration). Put them in a module called inbound. Shipments: read needs P.inboundShipments.view, writes need P.inboundShipments.edit, export needs P.inboundShipments.export. Lines: same permissions; a line belongs to a shipment through shipment_id. Add a searchText-style attribute on shipments that I can use for one free-text search across shipment number, PO number, partner, facility and carrier. Register both DataSources so the app serves them, and add a test for each definition.
```

There is no DataSource generator. Claude writes the type, the definition, the module index and the registry entry
from the table's columns, following `.cursor/rules/datasource-pattern.mdc`.

**7. Navigation**

```text
Set up the app's navigation in src/components/sidebar/modules/appPortal.ts: name the app "ExolUX Sample" in the sidebar, keep Home, and add a module group "Inbound" with one page entry "Shipments" at /inbound/shipments that requires P.inboundShipments.view. Create the page at that route as an empty shell for now (PageShell with the title "Inbound shipments" and a short placeholder), so the menu entry opens something.
```

**8. List page**

```text
Build the Inbound shipments list page at /inbound/shipments on the InboundShipment DataSource: a store hook, table columns, and core's PageLayoutTemplate. Columns: shipment number, PO number, partner, facility, carrier, status as a coloured badge, expected arrival, appointment, expected and received quantity with a small received-of-expected progress indicator. Default sort: expected arrival ascending. Users with P.inboundShipments.edit can add and edit a shipment in the side sheet form (shipment number, PO, partner, facility, carrier, status, expected arrival, appointment, quantities, notes); others see it read-only. No smart search yet, no export yet.
```

**9. Smart search**

```text
Add smart search to the Inbound shipments list: one free-text search over shipment number, PO, partner, facility and carrier (the searchText attribute), plus filters for status, partner, facility, carrier and expected arrival (date). Turn on natural-language search and saved views. Default filter when the page first opens: expected arrival this week, applied so it does not override a user's own default saved view. Also rename the sidebar section label that currently reads "ExolUX" above the Inbound group to "Operations".
```

Natural-language search needs an AI model provider, which phase 3 sets up. Until then the search box says it is
not available; the filters work.

**10. Peek sheet and export**

```text
Change the row click on the shipments list: instead of opening the edit form directly, open a read-only peek sheet with the shipment's key facts and its first lines, with an "Open shipment" link to the full detail page (/inbound/shipments/<id>) and, for users with P.inboundShipments.edit, an Edit button that switches to the form. Add the Export button to the list for users with P.inboundShipments.export.
```

**11. Detail page**

```text
Build the shipment detail page at /inbound/shipments/[id]: a header with shipment number, status badge, partner, facility, carrier, dates and received-of-expected progress; an editable form section for users with P.inboundShipments.edit (read-only for others); and the shipment's lines in an embedded table (line number, SKU, description, UOM, expected, received) on the InboundShipmentLine DataSource filtered by shipmentId. Include a "Back to shipments" link that returns to the list with the user's filters intact, a loading state, and a not-found state for a bad id. Make sure the page passes the sidebar access check.
```

**12. KPI cards**

```text
Add KPI cards above the shipments list: Scheduled, In transit, Arrived, Receiving, Completed and Past due (expected arrival before today and not Completed or Cancelled). The counts follow the list's smart-search filters but not the card's own dimension (faceted), so the cards always show the split of what the user searched for. Clicking a card filters the table to it; clicking it again clears it. Show which card is active.
```

**13. Overview page**

```text
Build an Inbound overview page at /inbound/overview and make it the app's landing page instead of the template's home page: a header with today's date; a KPI row (open shipments, arriving today, arriving in the next 7 days, past due, units expected this week, received percentage this week); a pipeline by status; arrivals for the next 7 days by day; top partners by open shipments; and the ten most recently updated shipments. One server action returns all of it in one call. Every number links into the shipments list pre-filtered to what it counts. Add the page to the sidebar above Shipments with P.inboundShipments.view.
```

**14. Tests, checks and docs**

```text
Finish phase 1: add the tests the testing rules call for on what we built (action, pure helpers, the key components and hooks as browser tests), run the full checks and fix what they find, and update AGENTS.md and README.md so they describe this app (ExolUX Sample: what it is, its pages, its data) instead of the template.
```

### After each step

Look before you go on. The habit that caught the most problems while the sample was built:

- Open the page in a real browser at desktop size (1440 × 900) and at phone size (390 × 844).
- Compare every number on the page with a SQL count.
- Run `pnpm typecheck` and the tests for what changed.
- Commit the step on its own.

## Phase 2: the shared database and the Datalake

Phase 2 starts from a finished phase 1. The app's schema moves to the shared `ux` database, where every ExolUX
app has a schema of its own, and the app gets a read-only page on Exol's Datalake.

| # | Step | What you ask for | What you get |
|---|---|---|---|
| 1 | Move to the shared database and turn the Datalake on | By hand: the schema and `.env`. Then: Datalake on, start the app | The app running in your schema in `ux`, through the tunnel, with the Datalake configured |
| 2 | Permissions for the Datalake page | View and export for one resource | The permissions and a second grants migration |
| 3 | A read-only DataSource on the Datalake | A DataSource over a Datalake view, with the columns you keep | A type, a read-only definition, a registry entry and a test |
| 4 | A read-only list page | A list with smart search, saved views, export and a peek sheet | A page nobody can add to, edit or delete from |
| 5 | Tests, checks and docs | Tests, a clean check run with a build, docs for two databases | A tested app whose README and AGENTS.md say where its data lives |

Three rules are decided for this phase:

- **You create the schema by hand.** A migration never creates a schema, in any environment, and Claude does not
  create it for you unless you explicitly ask.
- **Passwords are never checked in.** They come from your team's vault, you type them into `.env` (gitignored),
  and they never go into a prompt.
- **The shared database is shared.** Starting the app or running `pnpm migrate` applies every pending migration
  to whatever `.env` points at. The skill lists them and asks you first, every time.

### The prompts

**1. Move to the shared database and turn the Datalake on**

First, by hand. This part is yours: the skill walks you through it, and does not run it for you.

1. Keep the way back to your local database: `cp .env .env.local-pg` (it is gitignored, like every `.env*`
   file). Do not name the copy `.env.local`: the app loads that file.
2. Open the tunnel to the QA databases in a terminal of its own. `pnpm dev` opens it too, but only as it starts
   the app, and you need the schema first. The instance, project, zone and the two forwards are the `TUNNEL`
   constant in `scripts/dev.mjs`:

   ```bash
   gcloud compute ssh <instance> --project=<project> --zone=<zone> --tunnel-through-iap \
     --ssh-flag="-L 15432:<app database host:port>" --ssh-flag="-L 25432:<Datalake host:port>" --ssh-flag=-N
   ```

3. Connect to the database `ux` on `127.0.0.1:15432` with your SQL client and the credentials from the vault,
   and create the app's schema. One schema per app; the `vector` extension is already in `public` there.

   ```sql
   CREATE SCHEMA sample;
   ```

4. Edit `.env`. These lines change or are new; the users and passwords come from the vault:

   ```text
   DB_HOST=127.0.0.1
   DB_PORT=15432
   DB_NAME=ux
   DB_USER=
   DB_PASSWORD=
   DB_SSLMODE=no-verify
   DB_SEARCH_PATH=sample,public
   DATALAKE_DB_HOST=127.0.0.1
   DATALAKE_DB_PORT=25432
   DATALAKE_DB_NAME=postgres
   DATALAKE_DB_USER=
   DATALAKE_DB_PASSWORD=
   DATALAKE_DB_SSLMODE=no-verify
   DATALAKE_DB_SESSION_READ_ONLY=false
   ```

   Remove `DEV_TUNNEL=0`, leave `DATALAKE_DB_SEARCH_PATH` unset, and keep `WAYVO_INIT_ADMIN_PASSWORD`: the new
   schema is empty, so the next start is a first boot again. `no-verify` is for the tunnel only: its end,
   `127.0.0.1`, is not the name on the server's certificate. On QA the Datalake's database is named `postgres`,
   and its endpoint is a pooler that refuses session settings, hence the last line.

Then the prompt:

```text
My .env now points at the shared ux database, schema sample, which I created by hand and is empty, and at the Datalake. Show me which database and schema .env points at (not the passwords). Turn the databases.datalake block in config/default.yml back on. Then start the app with pnpm dev, which opens the tunnel, wait for the migrations to finish in the sample schema, and show me the row counts of my tables there.
```

Before it starts the app, Claude tells you which database and schema `.env` names and which migrations will run
(all of them: the schema is empty), and waits for your yes. In the sample 125 migrations ran into `sample` and
the seed ran again: 40 shipments, 140 lines. Sign in as `admin` with the password in `WAYVO_INIT_ADMIN_PASSWORD`;
users and saved views from the local database do not come along.

**2. Permissions for the Datalake page**

```text
Add permissions for the item master to src/lib/common/permissions.ts: a new category "Inventory" with one resource, items, and two permissions: view and export. Admins and app admins get both by default. Generate the grants migration with `pnpm wayvo grants:new`, run it on my database after showing me which database .env points at, and show me the grants.
```

`pnpm wayvo grants:new` is a dry run; `--write` writes the file. A second grants file on the same day is named
`<date>_permission_grants_2.sql`. The sample got four grant rows: `sample.items.view` and `sample.items.export`
for `admin` and `app_admin`.

**3. A read-only DataSource on the Datalake**

```text
Create a read-only DataSource ItemMaster on the Datalake view canonical_models.item_master_list (database `datalake`; read its columns from the database). Put it in a module called inventory. Query needs P.items.view, export needs P.items.export; nobody can insert, update or delete. Keep about twenty attributes: item ref (primary key), partner, item id, partner item id, description, status, presence, category, base UOM, each weight and weight UOM, case quantity, hazmat, quantity on hand, quantity available, facilities stocked, next expiry, updated at, and the view's search_text for free-text search. Register it and add a definition test.
```

For your own app, name your view or table and the columns you want: a Datalake view can have a hundred columns,
and the DataSource keeps only what the page shows. The definition names the database, the schema and the table
separately (`database: 'datalake'`, `schema: 'canonical_models'`, `tableName: 'item_master_list'`), is
`readOnly`, and grants query and export only.

**4. A read-only list page**

```text
Build a read-only Item master list page at /inventory/items on the ItemMaster DataSource: columns for item id, description, partner, status as a badge, presence, category, base UOM, on hand, available, facilities stocked, next expiry and updated at; default sort by item id. Smart search: free text over the search text, plus filters for partner, status, presence, category and hazmat. Saved views and export (for P.items.export). A row click opens a read-only peek sheet with the item's details grouped into Identity, Handling and Stock. No add, edit or delete anywhere. Add it to the sidebar as a new group "Inventory" with the entry "Item master", requiring P.items.view.
```

In the sample the list shows 81,149 rows, 50 at a time; the free text "candy" finds 533, and adding
Partner = SHPZ Inc leaves 14. The peek sheet has Close as its only button (`hideSaveWhenReadOnly`; the sample's
`phase-2` tag, built before that prop, shows a disabled "Save & close"). Natural-language search still needs
phase 3; use the filter builder.

**5. Tests, checks and docs**

```text
Finish phase 2: add the tests the testing rules call for on what we built, run the full checks (typecheck, biome, tests, build) and fix what they find, and update AGENTS.md and README.md: the app now lives in the shared ux database (schema sample, created by hand), reads the Datalake read-only, and needs the tunnel that pnpm dev opens.
```

`pnpm build` rewrites `src/lib/app-info.js`: do not commit that change.

### After each step

As in phase 1, and one more habit: before anything that starts the app or runs `pnpm migrate`, read which
database and schema `.env` names. To go back to the local database, stop the app and `cp .env.local-pg .env`.

## Phase 3: the assistant

Phase 3 starts from a finished phase 2. The app gets wayvo-rs and an AI model provider, a Command Center domain
for its own tables, and the page assistant on its pages.

| # | Step | What you ask for | What you get |
|---|---|---|---|
| 1 | wayvo-rs and the model provider | By hand: Rust, `.env`, the model key. Then: check it all, document it | wayvo-rs running beside the app, the models named, a natural-language search that works |
| 2 | A Command Center domain | A domain with a prompt, a schema, rules and example questions | One migration that survives an administrator's edits, and its embeddings filled with `pnpm wayvo cc:embed` |
| 3 | The page assistant | Ask AI on the list and the detail page, with facts and form filling | A launcher on those pages; the assistant knows the filters and the open record |
| 4 | Tests, checks and docs | Tests, a clean check run with a build, docs for the assistant | A tested app whose README and AGENTS.md say what the assistant knows |

Four rules are decided for this phase:

- **The model key is yours alone.** You put it in `.env` or type it into the AI Models admin page. Claude never
  asks for it, never prints it and never types it anywhere.
- **A failing model call is diagnosed, not guessed at.** The page says "Plain-English search is not available
  right now" or "An error occurred."; the HTTP status and the provider's code are in the server log and in the
  table `wv_ai_invocations`, column `error`, and in development the message on screen ends with them.
- **No prompt tells the assistant it is read-only or "cannot create" records.** Its queries only read and it
  never saves; when a page offers to fill a form or the filters, it does that and you save. An explicit "you
  cannot create" in a prompt makes it refuse (step 3).
- **The shared database is still shared.** The domain is a migration: Claude lists what would run and asks
  first. `pnpm wayvo cc:embed` in step 2 is the one thing that writes outside a migration (it fills the
  embeddings of the domain's rules and examples), and Claude asks before that too.

What needs what:

| Feature | wayvo-rs | A model |
|---|---|---|
| Natural-language search on a list | no | yes |
| Command Center chat and the page assistant | yes | yes |
| Filling the domain's embeddings (`pnpm wayvo cc:embed`) | yes | no |

### The prompts

**1. wayvo-rs and the model provider**

First, by hand. This part is yours: the skill walks you through it.

1. Install Rust with [rustup](https://rustup.rs) (`wayvo-rs/rust-toolchain.toml` pins the version), and sign in to
   gcloud twice: `gcloud auth login` for the tunnel, `gcloud auth application-default login` for the bucket.
2. Add these lines to `.env`:

   ```text
   WAYVO_RS_EMBEDDED=1
   WAYVO_RS_PORT=8790
   WAYVO_RS_TOKEN=
   WAYVO_RS_PG_TLS_PIN_SHA256=
   ```

   - `WAYVO_RS_PORT` is optional (default 8787); pick a free one when several apps run side by side.
   - `WAYVO_RS_TOKEN`: generate one with `openssl rand -hex 32`. Without it `pnpm dev` makes up a new token at
     every start, and `pnpm wayvo cc:embed` in step 2, run from a second terminal, is refused.
   - `WAYVO_RS_PG_TLS_PIN_SHA256`: the fingerprint of the shared database's certificate. wayvo-rs always
     verifies the certificate, and through the tunnel no CA vouches for it. With the tunnel open:

     ```bash
     openssl s_client -starttls postgres -connect 127.0.0.1:15432 </dev/null 2>/dev/null \
       | openssl x509 -noout -fingerprint -sha256
     ```

     The value is what follows `Fingerprint=`.
3. Give the app a model provider, one of two ways. Either way the account needs credits.
   - **A key in `.env`:** add `OPENROUTER_API_KEY=` with your key. The app then uses Claude Haiku 5.5 for the
     chat, the fast role and extraction, and Claude Sonnet 5.5 for the smart role
     (`src/lib/server/init/server-config.ts`). Only if your key's workspace is tied to a region, also
     `OPENROUTER_BASE_URL=https://us.openrouter.ai/api/v1`.
   - **The AI Models admin page** (the key is stored encrypted in the database): signed in as an admin, open
     Administration → Integrations → AI Models (`/admin/integrations/ai-models`). The header reads "Code
     configuration in force".
     1. **Connections** → **Add connection**: a name, the provider OpenRouter, "Enter a credential (stored
        encrypted)" → **Test** → save.
     2. **Models** → **Add model**, twice: `anthropic/claude-haiku-5.5` and `anthropic/claude-sonnet-5.5`, each
        with Tool calling, Structured output and Show in model picker.
     3. **Assignments**: Chat default, Fast and Extract → Haiku; Smart → Sonnet; Picker default → Haiku →
        **Save assignments**.
     4. **Use managed configuration**, confirm, then **Reload**: the header must read "Managed configuration in
        force". Until you press it the app stays on the code configuration, although the connection, the models
        and the assignments are all there. This is easy to miss, and it happened in the sample. "Return to code
        configuration" goes back.

   The sample runs on the managed configuration, with no key in `.env`. Both ways are supported and give the
   same models.

Then the prompt:

```text
My .env now has WAYVO_RS_EMBEDDED=1, a WAYVO_RS_PORT, the Postgres certificate pin and OPENROUTER_API_KEY. Check that wayvo-rs is up and that the models are configured, without printing any secret: call wayvo-rs health, tell me which models the app uses for chat, fast, smart and extract, and try a natural-language search on the shipments list. Then update README.md and AGENTS.md: what wayvo-rs is for, how pnpm dev runs it, and which features need it.
```

The first `pnpm dev` with the flag downloads the embedding model (about 0.5 GB) and PDFium into `wayvo-rs/`, then
builds wayvo-rs with cargo: a minute or more the first time, quick after that. Without Rust it warns and starts
the app alone. In the sample `http://127.0.0.1:8790/health` answered
`{"embed":"ready","utils":"ready","db":"ready"}`.

The step is done when one real search works: type a sentence in the shipments list's search box, press Enter,
and the filters appear as chips. In the sample "J.B. Hunt shipments arriving this week" gave the chips "Carrier
is J.B. Hunt" and "Expected arrival is this week" and 5 rows, as SQL does, in about 4 seconds. A second sentence
typed without clearing refines the chips already there ("in transit shipments for Delta Electronics" added
Status and Partner to them): clear the chips to start over. If the search says "not available", look at the
reason. In development the message itself ends with "Development only: …" and the provider's HTTP status and
code; the dev server's log has one line for the call (`[AI] model call failed …`); and the database has every
call:

```sql
SELECT created_at, source, model_id, error FROM sample.wv_ai_invocations ORDER BY created_at DESC LIMIT 5;
```

That is how the sample found a key without credits (HTTP 402), and a key tied to a region (403). Every model
call is a row in that table: `source` is `smart_search_nl_parse` for the search, and `chat` for each step of an
assistant answer. With the key in `.env`, `error` holds the provider's message, redacted; under the managed
configuration it holds the status and the code only, and **Test** on the AI Models page shows the provider's own
words. Health alone proves nothing about the model.

**2. A Command Center domain**

```text
Add a Command Center domain for inbound shipments with a hand-written migration: domain "Inbound" (slug inbound, icon Truck) for admins and app admins, page routes /inbound/**, a base prompt that explains the two tables sample.inbound_shipment and sample.inbound_shipment_line, the status values and what past due means, and says that the assistant never saves or changes a shipment itself but runs a page action when the page offers one, a greeting and five suggested questions; one domain schema describing both tables (column descriptions, status values, synonyms like ASN, the line-to-shipment relationship); and five business rules and five example questions with SQL. Use fixed ids and upserts that do not overwrite an admin's later edits. Do not put the schema name of other apps anywhere. Run it on my database, then fill the embeddings with `pnpm wayvo cc:embed`, and show me the domain answering one question in Command Center.
```

For your own app, name your tables, what each status means, the terms your pages already compute ("open", "past
due") and the questions people will ask.

This is the prompt to give today; the sample's differed in two places. It had no clause about page actions:
its domain prompt then said "you cannot create, change or cancel a shipment", in step 3 the assistant refused
to open the Add shipment form, and the sample needed a second migration to correct that one paragraph. And it
said "then fill the embeddings through wayvo-rs": the sample wrote a script of its own for that, before the
Foundation had the `cc:embed` command.

The sample got one migration, `migrations/20261201_cc_inbound_domain.sql` (1 domain, 1 schema, 5 rules, 5
examples). A few things to know:

- A domain is rows in the Foundation's `cc_*` tables, which an administrator can edit under Command Center →
  Settings. The migration only seeds them, with fixed ids and upserts that leave an edited row alone, so running
  it again changes nothing.
- The migration writes the table names bare (`inbound_shipment`), with no schema: Command Center reads a bare
  name as a table in the app's own schema, and refuses any table the domain does not list.
- Its first line is `-- requires-feature: commandCenter`.
- A migration cannot reach wayvo-rs, so the rules and examples start without embeddings, and Command Center does
  not find a rule until it has one. Run `pnpm wayvo cc:embed --domain inbound` in a second terminal while
  `pnpm dev` runs; it writes only the embeddings and is safe to run again. `pnpm wayvo cc:embed --check` only
  counts the rows that still lack one. The sample, with its own script, embedded 5 + 5 rows, and a second run
  embedded none.
- `/command-center` then shows the Inbound card; its page shows the greeting "Ask about inbound shipments" and
  five suggestion chips.

Then ask a question and compare the answer with SQL. In the sample the "Past due" chip answered 4 shipments
(ASN-100241, -100245, -100247, -100248) and named the rule it applied ("Rules applied: Past due shipment"), in
about 14 seconds; "Which partner has the most open shipments?" answered Cascade Home Goods with 6, in about 12.
Both equal SQL. Your numbers will differ: a seed's dates move with the day it ran. A model can also add a wrong
remark beside a right number (one answer ranked a volume wrongly), so check what you will rely on.

A user needs more than a role the domain lists: Command Center also needs `core.ccDomains.use`, which the
Foundation grants to `admin`, `command-center-admin` and `command-center-user`. Give an app admin the role
`command-center-user`; granting the key to `app_admin` from the app's own migration has no effect.

**3. The page assistant**

```text
Turn on the page assistant for the Inbound shipments list and the shipment detail page: declare each page to Command Center with the inbound domain, a one-paragraph summary of what the page shows, three suggested questions, and facts the assistant should know (the active filters and KPI card on the list; the shipment number and status on the detail page). On the list, also let the assistant fill the filters and the new-shipment form through PageLayoutTemplate's pageAssistant prop.
```

In the sample the "Ask AI" button (round, bottom right) appeared on the shipments list and the shipment page,
and not on the item master. The panel read "Looking at: Inbound shipments · 3 facts" with the chips Past due
here, Biggest arrivals and Show in transit. A page has the button only when it declares itself with
`useCommandCenterPage`; the `pageAssistant` prop alone does not show it.

What the sample showed:

- On the list filtered to this week, "Past due here" answered 3 shipments (ASN-100245, -100247, -100248) and
  noted a fourth outside the filter, in about 14 seconds.
- "Show only shipments in transit for Delta Electronics" set the chips to Expected arrival is this week, Status
  is In Transit and Partner is Delta Electronics: 3 rows, as SQL gives, in 6 seconds, on a phone too. The
  "this week" chip stayed: the assistant refines the filters that are there.
- "Create a shipment for PO-12345 from Acme Outdoor Co" was first refused ("I can't create shipments…"), because
  the agent's prompt and the domain's prompt both said it could not create records. With both corrected, the Add
  shipment form opened with PO number and Partner filled and a card saying "Not saved yet. Review it and click
  Save."; after Cancel there were still 40 shipments. The template's agent prompt
  (`src/app/(secure)/(cc)/command-center/[domainSlug]/[[...id]]/server/prompt.ts`) is already corrected, and the
  step 2 prompt above asks for the right domain prompt.
- On the page of ASN-100241, "Is it late?" answered past due by 4 days, 170 of 230 units (74%), from the facts
  the page states, without a query, in 7 seconds.

Compare each answer with the page and with SQL: the wording changes from one run to the next.

**4. Tests, checks and docs**

```text
Finish phase 3: add the tests the testing rules call for on what we built (the domain migration's shape, the page-assistant declarations), run the full checks (typecheck, lint, tests, build) and fix what they find, and update AGENTS.md and README.md: Command Center has an Inbound domain, the shipments pages have the page assistant, and what a developer needs locally (wayvo-rs, the model key).
```

The sample's `phase-3` tag ended with 48 test files and 280 tests passing; that count includes the tests of its
own embedding script, which its prompt also asked for and `pnpm wayvo cc:embed` has since replaced. No test
needs wayvo-rs, a database or a model: the migration is tested as text.

### After each step

As in phase 2, and one more habit: an answer from the assistant is checked like any number on a page, against
SQL. When an AI feature fails, read the reason (the server log, `wv_ai_invocations.error`) before changing
anything.

## Where to read more

- [`.cursor/rules/project.mdc`](../../.cursor/rules/project.mdc): the checklist for a new app, migration rules and
  the gotchas.
- [`AGENTS.md`](../../AGENTS.md): what is in the template and the commands.
- [`.cursor/rules/command-center-pattern.mdc`](../../.cursor/rules/command-center-pattern.mdc): a Command Center
  domain, its embeddings, the page assistant and a failed model call (the Foundation's rule).
- [ExolUX Foundation: Framework and Guardrails](ExolUX%20Foundation%20Framework%20and%20Guardrails.md): what every
  ExolUX app shares.
