# Phase 2: the shared database and the Datalake

Five steps, one commit each. The app's schema moves from the local Postgres to the shared `ux` database, and the
app gets a read-only page on Exol's Datalake. Still no AI model provider: that is phase 3. Run the steps as
`SKILL.md` says: show the prompt, do the work, verify, show the result, commit, stop.

Phase 2 starts from a finished phase 1 (all fourteen steps, checks passing). Each step has the same parts as in
`phase-1.md`: **Ask for**, **Prompt**, **Sample**, **Done when**, **Commit** and **Gotchas**.

The sample's values: schema `sample` in the database `ux`; the Datalake view `canonical_models.item_master_list`
(about 110 columns, 81,149 rows on QA when the sample was built); permissions `P.items.view` / `.export` in a new
category "Inventory"; DataSource `ItemMaster` in the module `inventory`; the page `/inventory/items`. The finished
sample is the repository `greenbox-software/exol-ux-sample`, tag `phase-2`; if the developer has a checkout, its
files are the worked example (ask where it is; do not assume a path).

| # | Step | Sample commit message |
|---|---|---|
| 1 | Move to the shared database and turn the Datalake on | Shared database and Datalake on |
| 2 | Permissions for the Datalake page | Permissions: items view and export, with grants |
| 3 | A read-only DataSource on the Datalake | DataSource: ItemMaster, read-only on the Datalake |
| 4 | A read-only list page | Item master list page on the Datalake |
| 5 | Tests, checks and docs | Tests, checks and docs for phase 2 |

## Rules of this phase

These are decided. Do not reopen them, and do not work around them.

- **The developer creates the schema by hand.** A migration never creates a schema, in any environment, and
  neither do you: walk the developer through it. Run the `CREATE SCHEMA` yourself only when the developer
  explicitly asks you to, in this conversation, for that schema.
- **Passwords are never checked in, and you do not handle them.** The database users and passwords come from the
  team's vault and live in `.env` (gitignored) and in the deployment's secrets. The developer types them into
  `.env`. Never write a password or a user name into `.env`, a prompt, a commit, the chat or a screenshot, unless
  the developer explicitly asks you to write a value they give you into `.env`; never echo it back.
- **The shared database is shared.** Starting the app or running `pnpm migrate` applies every pending migration to
  whatever `.env` points at. Before each such command in this phase: read the `DB_HOST`, `DB_PORT`, `DB_NAME` and
  `DB_SEARCH_PATH` lines (only those), say which database and schema they name, list the migrations that would
  run, and ask. Every time, not once per session.
- **The app writes to its own schema only.** Other apps have schemas in the same database. Never `DROP`,
  `TRUNCATE` or alter anything outside the app's schema, and never run ad hoc DDL in it: schema changes are
  migrations.
- **The Datalake is read-only.** Nothing writes there, and nothing joins the two databases.

---

## Step 1. Move to the shared database and turn the Datalake on

**Goal**: the app runs against its own schema in the shared `ux` database, through the tunnel `pnpm dev` opens,
with the `datalake` database configured. One part is done by the developer by hand; then one prompt.

**Ask for**: the schema name (the app's own; usually the app id, the same as in phase 1); confirmation that the
developer has the gcloud CLI, access to the QA bastion, and the app's database user and the Datalake's read-only
user in the team's vault. Do not ask for the passwords.

**By hand first: the developer does this, you guide.** Say what each part is for, wait for the developer to
report it done, and do not run the SQL or type the credentials yourself (see the rules above).

1. **Keep the way back.** Copy the local settings aside: `cp .env .env.local-pg`. Check that the copy is ignored
   (`git check-ignore .env.local-pg`); if it is not, add it to `.gitignore` before anything else. Do not name it
   `.env.local`: `pnpm dev` and Next.js load that file, and it would win over `.env`.
2. **Open the tunnel.** `scripts/dev.mjs` opens it only as part of starting the app, which is too early here:
   starting the app runs migrations. The developer opens the same tunnel alone, in a terminal of their own; the
   instance, project, zone and forwards are the `TUNNEL` constant in `scripts/dev.mjs`:

   ```bash
   gcloud compute ssh <instance> --project=<project> --zone=<zone> --tunnel-through-iap \
     --ssh-flag="-L 15432:<app database host:port>" --ssh-flag="-L 25432:<Datalake host:port>" --ssh-flag=-N
   ```

   `127.0.0.1:15432` is then the shared app database and `127.0.0.1:25432` the Datalake. A later `pnpm dev` sees
   the ports answer and uses this tunnel.
3. **Create the schema.** The developer connects to the database `ux` on `127.0.0.1:15432` with their SQL client
   and the credentials from the vault, and runs:

   ```sql
   CREATE SCHEMA <schema>;
   ```

   One schema per app. The `vector` extension is already in `public` there: do not create it. If the app's
   database user is not the one that created the schema, the owner also gives it DDL rights in the schema
   (`project.mdc`, step 6). If the developer may not create a schema, the database owner does it: stop until it
   exists.
4. **Point `.env` at it.** The developer edits `.env`: these lines change or are added, the rest stays.

   ```text
   DB_HOST=127.0.0.1
   DB_PORT=15432
   DB_NAME=ux
   DB_USER=<the app's database user, from the vault>
   DB_PASSWORD=<from the vault>
   DB_SSLMODE=no-verify
   DB_SEARCH_PATH=<schema>,public
   DATALAKE_DB_HOST=127.0.0.1
   DATALAKE_DB_PORT=25432
   DATALAKE_DB_NAME=postgres
   DATALAKE_DB_USER=<the read-only user, from the vault>
   DATALAKE_DB_PASSWORD=<from the vault>
   DATALAKE_DB_SSLMODE=no-verify
   DATALAKE_DB_SESSION_READ_ONLY=false
   ```

   Remove `DEV_TUNNEL=0`, and do not set `DATALAKE_DB_SEARCH_PATH`. `WAYVO_INIT_ADMIN_PASSWORD` must still be
   set: the new schema is empty, so the next start is a first boot again.

**Prompt**

```text
My .env now points at the shared ux database, schema <schema>, which I created by hand and is empty, and at the Datalake. Show me which database and schema .env points at (not the passwords). Turn the databases.datalake block in config/default.yml back on. Then start the app with pnpm dev, which opens the tunnel, wait for the migrations to finish in the <schema> schema, and show me the row counts of my tables there.
```

**Sample**

```text
My .env now points at the shared ux database, schema sample, which I created by hand and is empty, and at the Datalake. Show me which database and schema .env points at (not the passwords). Turn the databases.datalake block in config/default.yml back on. Then start the app with pnpm dev, which opens the tunnel, wait for the migrations to finish in the sample schema, and show me the row counts of my tables there.
```

Result: `config/default.yml` only.

```yaml
databases:
  datalake:
    port: 5432
    poolMax: 10
```

`pnpm dev` opened 15432 and 25432 through the QA bastion; 125 migrations ran into `sample`; the seed ran again
(40 shipments, 140 lines); sign-in as `admin` with the password in `WAYVO_INIT_ADMIN_PASSWORD`.

**How**

1. Read the four `DB_*` lines named in the rules and the `DATALAKE_DB_HOST`, `_PORT` and `_NAME` lines; nothing
   else from `.env`. State them. If `DB_HOST` is not `127.0.0.1`, `DB_PORT` is not `15432`, `DB_NAME` is not
   `ux`, or the first schema of `DB_SEARCH_PATH` is not the app's own, stop: the manual part is not done.
2. Restore the `databases.datalake` block exactly as the template has it and delete the phase 1 note.
3. **Before the first start, list and ask.** The schema is empty, so every migration is pending: core's (count
   the files in `node_modules/@wayvo-ai/core/migrations/`) and the app's own, which you name one by one from
   `migrations/` (the tables, each grants file). Say which of them seed rows. Ask: "Start the app and apply
   these to `<schema>` in `ux`?" Start only on a yes.
4. `pnpm dev`. Wait for the tunnel line and for the migrations to finish. Read the counts back with SQL, with
   the schema written out (`SELECT count(*) FROM <schema>.<table>`), using the connection the app uses; do not
   print the connection string.

On a later start in this phase the schema is not empty: the pending files are those in `migrations/` and core's
that `SELECT name FROM <schema>.wv_migrations` does not list.

**Done when**: the dev server log shows the tunnel ready and the migrations finished; core's `wv_*` / `cc_*`
tables and the app's tables are in `<schema>` and none of them in `public`; the row counts equal what the seed
gave locally (the sample: 40 and 140); the developer has signed in as `admin`; the phase 1 pages load, at
1440 × 900 and 390 × 844, with the same numbers as SQL.

**Commit**: "Shared database and Datalake on" (`config/default.yml` only; `.env` and `.env.local-pg` are never
committed).

**Gotchas**

- Boot and `pnpm migrate` refuse a `DB_SEARCH_PATH` whose first schema does not exist ("Create it (CREATE SCHEMA
  …) or fix DB_SEARCH_PATH. No migration was run."). That is the check doing its job: the schema is created by
  hand, never by making the check pass another way.
- A new schema is a fresh first boot. `WAYVO_INIT_ADMIN_PASSWORD` must be set again, or the boot stops. Users,
  roles given by hand, saved views and rows added in the local database do not come along.
- Seed rows in a migration run again in the new schema, and would in every environment the app is deployed to.
  For a real app, say so before the start and ask whether the seed should exist there; an applied migration
  cannot be edited afterwards.
- `pnpm dev` opens the tunnel only when `DB_PORT` or `DATALAKE_DB_PORT` is a tunnel port (15432, 25432) and
  `DEV_TUNNEL` is not `0`. It needs the gcloud CLI, signed in, with access to the bastion; without them it warns
  and starts anyway, and every connection then fails.
- The tunnel ends at `127.0.0.1`, which the server's certificate does not name: hence `no-verify` for both
  databases. That is a development setting. A deployment reaches the databases directly and verifies.
- `env.example.txt` shows `DATALAKE_DB_NAME=datalake` for a local stand-in. On QA the Datalake's database is
  named `postgres`.
- The QA Datalake endpoint is a pooler that refuses session settings. `DATALAKE_DB_SESSION_READ_ONLY=false` tells
  core to send none, and a search path is a session setting too, so `DATALAKE_DB_SEARCH_PATH` stays unset: each
  DataSource names `schema: 'canonical_models'` itself (step 3).
- With the `databases.datalake` block on and a `DATALAKE_DB_*` value missing, boot stops with "host is required
  when url is not set → at databases.datalake".
- To go back to the local database: stop the app, `cp .env.local-pg .env`, start the container. The phase 1
  note in `config/default.yml` is gone, so either keep the `DATALAKE_DB_*` lines or comment the block out again.

---

## Step 2. Permissions for the Datalake page

**Goal**: the permissions the new page and its DataSource require, with their grants. The same work as phase 1
step 5, now against a shared database.

**Ask for**: the category title, the resource name (camelCase: it becomes `P.<resource>`), the actions (a
read-only resource has no `edit`: the sample used `view` and `export`), and which roles hold them by default.

**Prompt**

```text
Add permissions for <things> to src/lib/common/permissions.ts: a new category "<Category>" with one resource, <things>, and two permissions: view and export. Admins and app admins get both by default. Generate the grants migration with `pnpm wayvo grants:new`, run it on my database after showing me which database .env points at, and show me the grants.
```

**Sample**

```text
Add permissions for the item master to src/lib/common/permissions.ts: a new category "Inventory" with one resource, items, and two permissions: view and export. Admins and app admins get both by default. Generate the grants migration with `pnpm wayvo grants:new`, run it on my database after showing me which database .env points at, and show me the grants.
```

Result, in `permissions.ts` (excerpt):

```ts
inventory: {
  title: 'Inventory',
  resources: {
    // Read-only data from the Datalake: there is nothing to edit, so no edit permission.
    items: {
      title: 'Item master',
      defaultRoles: [CORE_ROLES.admin, CORE_ROLES.app_admin],
      permissions: {
        view: { title: 'View the item master', description: '…' },
        export: { title: 'Export the item master', description: '…', implies: ['items.view'] },
      },
    },
  },
},
```

and `migrations/20261201_permission_grants_2.sql`, one `INSERT … SELECT` per permission. Four grant rows:
`sample.items.view` and `sample.items.export` for `admin` and `app_admin`.

**How**: `pnpm wayvo grants:new` is a dry run: read what it would write. Then `pnpm wayvo grants:new --write`.
Then state the database and schema `.env` names, name the one pending file, and ask before `pnpm migrate`. Show
the grants with the schema written out:

```sql
SELECT role_code, permission_key FROM <schema>.wv_role_permissions WHERE app_id = '<appId>' ORDER BY 2, 1;
```

**Done when**: the keys read `<appId>.<resource>.<action>`; the query shows one row per new permission and role
(the sample: 2 keys × 2 roles) beside the phase 1 grants; `pnpm typecheck` and `pnpm test --run` pass.

**Commit**: "Permissions: `<things>` view and export, with grants" (`permissions.ts` and the new migration).

**Gotchas**

- A second grants file on the same day is named `<date>_permission_grants_2.sql`: `grants:new` picks the next
  free name that sorts after every existing migration. Let it; never rename the file.
- `grants:new` reads the migration files, not the database, and writes only grants no earlier file covers. If
  the dry run lists a phase 1 permission, an earlier grants file was edited or is missing: stop and say so.
- `pnpm migrate` now runs against the shared database. Ask first, as the rules say, even for one small file.
- `pnpm migrate` needs the tunnel. If the dev server is not running, the tunnel the developer opened in step 1
  must be.
- Use `pnpm wayvo`, this app's script, never `pnpm exec wayvo`, which skips it.

---

## Step 3. A read-only DataSource on the Datalake

**Goal**: one DataSource over a Datalake view or table, read-only, registered, with a definition test. Read
`.cursor/rules/secondary-databases.mdc` first.

**Ask for**: the view or table with its schema (`canonical_models.<name>`); which of its columns to keep (a
Datalake view can have a hundred: keep what the page shows) and which is the primary key; the DataSource id and
module; the permissions for query and export; which column or columns the free-text search covers.

**Prompt**

```text
Create a read-only DataSource <Id> on the Datalake view <schema>.<view> (database `datalake`; read its columns from the database). Put it in a module called <module>. Query needs P.<resource>.view, export needs P.<resource>.export; nobody can insert, update or delete. Keep these attributes: <the key (primary key), the columns>, and <the view's search column, or the columns to search> for free-text search. Register it and add a definition test.
```

**Sample**

```text
Create a read-only DataSource ItemMaster on the Datalake view canonical_models.item_master_list (database `datalake`; read its columns from the database). Put it in a module called inventory. Query needs P.items.view, export needs P.items.export; nobody can insert, update or delete. Keep about twenty attributes: item ref (primary key), partner, item id, partner item id, description, status, presence, category, base UOM, each weight and weight UOM, case quantity, hazmat, quantity on hand, quantity available, facilities stocked, next expiry, updated at, and the view's search_text for free-text search. Register it and add a definition test.
```

Result: `src/lib/common/ds/types/inventory/ItemMaster.ts`, `src/lib/server/ds/defs/inventory/ItemMasterDS.ts`,
`inventory/index.ts`, the registry entry in `src/lib/server/ds/defs/index.ts`, and
`inventory/__tests__/item-master-ds.test.ts` (9 tests). Twenty attributes over a view of about 110 columns.

The definition's frame:

```ts
export const ItemMasterDS: DataSource<ItemMaster> = {
  ...DefaultDataSource,
  id: 'ItemMaster',
  database: 'datalake',
  schema: 'canonical_models',
  tableName: 'item_master_list',
  readOnly: true,
  description: "One row per partner and item … Read-only: the rows come from the Datalake view …",
  attributes: [ /* one per column kept */ ],
  // Query and export only: with no insert, update or delete key, core refuses those for everyone.
  access: {
    query: P.items.view,
    export: P.items.export,
  },
};
```

Every attribute is read-only. The sample wrote one small helper so that none can forget it:

```ts
function col(code, name, type, column, description, extra = {}): Attribute<ItemMaster> {
  return { ...DefaultAttribute, insert: false, update: false, audit: false, code, name, type, column, description, ...extra };
}
// the key
col('itemRef', 'Item Ref', 'Text', 'item_ref', "The view's key for the item …", { primary: true, optional: false, export: false }),
// a SQL numeric, a SQL date
col('qtyOnHand', 'On Hand', 'Number', 'qty_on_hand', '…', { allowDecimals: true }),
col('nextExpiry', 'Next Expiry', 'Date', 'next_expiry', '…', { excludeTime: true }),
// the view's own search column: filter only
col('searchText', 'Search Text', 'Text', 'search_text', '…', { select: false, export: false }),
```

When the view has no search column, write the calculated `concat_ws` attribute of phase 1 step 6 instead.

**How**: read the columns and their types from the Datalake, not from memory (the developer's SQL client, or a
read-only query through the tunnel):

```sql
SELECT column_name, data_type FROM information_schema.columns
 WHERE table_schema = '<schema>' AND table_name = '<view>' ORDER BY ordinal_position;
```

Check the key before trusting it: `SELECT count(*), count(DISTINCT <key>) FROM <schema>.<view>` must give the
same number twice. The row type follows phase 1 step 6; a column that can be null is `T | null`, and a code
column (status, presence) is a `const` array, its union type and a label map.

**Tests**: as in phase 1, plus what makes this DataSource different: `database`, `schema` and `tableName` apart;
`readOnly` true; the access spec equal to exactly `{ query, export }`; `audit` and `publishSSE` unset; every
attribute `insert: false, update: false`; one attribute per column kept, each of the type the view gives it.

**Done when**: `pnpm typecheck` passes; the definition test passes; `pnpm test --run` passes; the app boots with
the DataSource registered (registration fails loudly, see the gotchas). Nothing reads it in a browser until
step 4.

**Commit**: "DataSource: `<Id>`, read-only on the Datalake".

**Gotchas**

- `readOnlyAccess(...)` grants query only: export is not implied, and the Export button stays disabled for
  everyone. A read-only DataSource that exports spells the access out, `{ query, export }`, with no write key.
  Do not use `accessSpec({ read, write, export })` here: it has a write key (`secondary-databases.mdc`).
- A DataSource on a secondary database must have `readOnly: true`, no insert, update or delete access, and no
  `audit` or `publishSSE`. Registration fails with one error listing every DataSource that breaks this or names
  a database that is not configured.
- `tableName` is quoted by core: `'canonical_models.item_master_list'` is looked up as one name. The schema goes
  in `schema`. With no `DATALAKE_DB_SEARCH_PATH` (step 1), every Datalake DataSource names its schema.
- The free-text operator is `like`, with `ignoreCase: true` unless the column is already lower-case. `contains`
  and `con` are not operators and the server refuses the filter (`datasource-pattern.mdc`, "Querying", lists the
  operators of each type).
- Codes arrive as codes (`wms_only`, `active`). The sample labels them in the UI, so an export carries the
  codes. If the developer wants labels in the export, say so in the prompt and add label attributes
  (a calculated `CASE`).
- The definition test imports the registry, which loads every definition: mock `@wayvo-ai/core/server` (a
  factory with the names the phase 1 definitions use) as well as `@wayvo-ai/core/ds`
  (`vi.mock('@wayvo-ai/core/ds', () => import('@wayvo-ai/core/common'))`, as in phase 1 step 6).
- Joins and calculated attributes stay inside the Datalake. A page that needs both databases reads them
  separately.
- The first query after a start took about 9 seconds in the sample (compilation and the pool opening), then
  about 0.8 seconds each through the tunnel. That is the tunnel, not the view.
- QA data is thin: in the sample most items were WMS only and the category was mostly empty. Pick the columns
  to demo from what the data holds, after looking at it.

---

## Step 4. A read-only list page

**Goal**: a list page on the Datalake DataSource: columns, smart search, saved views, export, and a read-only
peek sheet on row click. No add, edit or delete anywhere. It reuses what phase 1 steps 7 to 10 taught, in one
step.

**Ask for**: the route, the sidebar group and entry (titles, icons); the columns in order and how each shows
(badge, date format, number); the default sort; the filters and of what kind (fixed values, values from the
data, flag); the default filter, if any; the groups of facts in the peek.

**Prompt**

```text
Build a read-only <Things> list page at /<group>/<page> on the <Id> DataSource: columns for <columns, with how special ones show>; default sort by <attribute>. Smart search: free text over <the search attribute>, plus filters for <columns>. Saved views and export (for P.<resource>.export). A row click opens a read-only peek sheet with the <thing>'s details grouped into <groups>. No add, edit or delete anywhere. Add it to the sidebar as a new group "<Group>" with the entry "<Page>", requiring P.<resource>.view.
```

**Sample**

```text
Build a read-only Item master list page at /inventory/items on the ItemMaster DataSource: columns for item id, description, partner, status as a badge, presence, category, base UOM, on hand, available, facilities stocked, next expiry and updated at; default sort by item id. Smart search: free text over the search text, plus filters for partner, status, presence, category and hazmat. Saved views and export (for P.items.export). A row click opens a read-only peek sheet with the item's details grouped into Identity, Handling and Stock. No add, edit or delete anywhere. Add it to the sidebar as a new group "Inventory" with the entry "Item master", requiring P.items.view.
```

Result, under `src/app/(secure)/(app)/inventory/items/`: `page.tsx`, `page-content.tsx`, `hooks/use-store.ts`,
`use-table-columns.tsx`, `use-smart-search-columns.ts`, `use-filter-options.ts`, `components/item-peek.tsx`,
`item-status-badge.tsx`, `lib/labels.ts`; the sidebar group in `appPortal.ts`. What makes the page read-only, in
`page-content.tsx`:

```tsx
const READ_ONLY_REASON = 'Read-only. The item master comes from the Datalake.';
const readOnly = () => READ_ONLY_REASON;
// …
<PageLayoutTemplate
  title="Item master"
  store={store}
  smartSearchColumns={smartSearchColumns}
  enableNaturalLanguageSearch
  tableColumns={tableColumns}
  pageId={ITEM_MASTER_PAGE}
  itemId={ITEM_MASTER_ITEM}
  editForm={<ItemPeek store={store} />}
  editFormLayout="sheet"
  rowClickToEdit
  editReadOnlyReason={readOnly}
  hideSaveWhenReadOnly
  hideAddButton
  showExportButton
  exportFilename="item-master"
  exportTimeZone={exportTimeZone}
/>
```

This is the read-only list of `page-pattern.mdc`: no Add (`hideAddButton`), no Delete (the sheet offers it only
when `allowDelete` is set), every row read-only with a reason, and no Save in the sheet (`hideSaveWhenReadOnly`).
The page bootstraps as the phase 1 list does (`useListBootstrap`, then the effect on `filtersKey`), with
`defaultFilters: () => []` when it opens unfiltered. The store reads 50 rows with the count,
`autoQuery: false`, `sort: { itemId: 1 }`; the filter options have a store of their own. The smart-search
columns:

```ts
{ key: 'searchText', label: 'Item text contains', type: 'Text', defaultOperator: 'like' },
select('partnerName', 'Partner', options.partnerName),      // from the data: one grouped read
select('status', 'Status', STATUS_OPTIONS, true),           // a fixed list of { value, label }
{ key: 'hazmat', label: 'Hazmat', type: 'Boolean', defaultOperator: 'istrue' },
```

The peek is a component that reads `useCurrentRowSync(store)` and renders facts in groups (`<dl>` in
sections): no inputs, no buttons, and no read of its own, since the list already holds the row.

**Done when**: the sidebar shows the group and the entry; the table's count equals `SELECT count(*)` on the view
(the sample: 81,149); the free-text filter and each select narrow the rows to the SQL count for the same
condition (the sample: "candy" 533; plus Partner = SHPZ Inc 14; Status = Active 155; plus Category = GROCERY
21); each select from the data lists the distinct values; a row click opens the sheet with the reason, the
groups and the right values, nothing in it can be typed into, and Close is its only button; there is no Add
and no Delete; a saved view
saves and survives a reload; Export offers CSV and Excel and a downloaded file's row count matches a filtered
table (export a small filtered set, not the whole view); screenshots at 1440 × 900 and 390 × 844, with the sheet
open and with a long chip in the filter bar (at 390 the chip is cut short and the page does not scroll
sideways).

**Commit**: "`<Things>` list page on the Datalake".

**Gotchas**

- `hideSaveWhenReadOnly` leaves the Save buttons out of a read-only sheet; without it "Save & close" stays,
  disabled, with the reason as its tooltip. `hideAddButton` removes Add. Delete is opt-in: leave `allowDelete`
  unset and the sheet has none.
- `editReadOnlyReason` returns the reason for every row here: there is no edit mode to switch to, so none of
  phase 1's `editing` state.
- On a view this size, time each filter-options read before using it (`groupBy` on that attribute): in the
  sample partner and category took about 0.8 seconds each (14 and 6 values), which is fine. Status and presence
  are fixed lists in code, so nothing reads them. Never load a filter's options by reading rows.
- At phone width a long filter chip is cut short inside the search; no class names are needed for it.
- The filter picker lists the fields alphabetically, not in the order the columns are declared.
- The list queries as soon as a filter changes (a chip completed, removed or clicked away from): nobody presses
  Search. That is `searchOnBlur` on `PageLayoutTemplate`, on by default; `searchOnBlur={false}` keeps chips
  pending until the Search button is pressed. When you demonstrate a filter, do not click Search after it.
- Core's Number cell prints the raw value (`6624`), which is right for an id. For a quantity pass
  `fractionDigits={0}` (`6,624`) or `currency` (`table-columns-pattern.mdc`). The peek is not a table cell: it
  formats its numbers itself.
- A list over a large view reads one page with its count. Do not raise `limit` to "show everything", and do not
  add KPI cards without timing their grouped read first.
- A new user's filter bar opens in natural-language mode, which needs an AI model provider (phase 3). Until
  then it answers "not available": verify with the filter builder.
- Stores outlive the page, and so do their filters. A second list page needs its own `page` and `alias`.

---

## Step 5. Tests, checks and docs

**Goal**: the tests the testing rules call for on phase 2's work, a clean run of every check including a build,
and docs that say where the app now lives.

**Ask for**: nothing new. Confirm the sentence that describes where the data lives.

**Prompt**

```text
Finish phase 2: add the tests the testing rules call for on what we built, run the full checks (typecheck, biome, tests, build) and fix what they find, and update AGENTS.md and README.md: the app now lives in the shared ux database (schema <schema>, created by hand), reads the Datalake read-only, and needs the tunnel that pnpm dev opens.
```

**Sample**

```text
Finish phase 2: add the tests the testing rules call for on what we built, run the full checks (typecheck, biome, tests, build) and fix what they find, and update AGENTS.md and README.md: the app now lives in the shared ux database (schema sample, created by hand), reads the Datalake read-only, and needs the tunnel that pnpm dev opens.
```

Result: `components/item-peek.browser.test.tsx`, `hooks/use-smart-search-columns.browser.test.tsx`,
`lib/labels.test.ts`, `src/test/inventory-nav.test.ts` (the page is in the navigation behind its permission);
`AGENTS.md` and `README.md` rewritten for two databases. 45 test files, 241 tests passed, 1 skipped; the build
passed.

**What the docs must now say**: the app database is the schema `<schema>` in the shared `ux` database, created
by hand by the database owner and never by a migration, and the app writes nowhere else; the Datalake is read
through the `datalake` database, read-only, and nothing joins the two; development needs the tunnel (`pnpm dev`
opens it; gcloud CLI and bastion access; ports 15432 and 25432); migrations on the shared database are asked
about first. The README's `.env` example names hosts, ports and database names and leaves every user and
password empty.

**Done when**: `pnpm typecheck && pnpm format && pnpm lint:all && pnpm test --run` passes, and you state the
numbers; `pnpm build` passes; `pnpm check:unused` reports nothing the phase added; `AGENTS.md` and `README.md`
describe the shared database, the Datalake and the tunnel and hold no credential (search the diff for the user
names and for `PASSWORD=` followed by a value before committing); `git status` is clean after the commit. Tag
the result if the developer wants (`phase-2` in the sample).

**Commit**: "Tests, checks and docs for phase 2".

**Gotchas**

- `pnpm build` rewrites `src/lib/app-info.js` (`scripts/set-version.js`). Do not commit that change:
  `git checkout src/lib/app-info.js`.
- `pnpm build` and a running `pnpm dev` can share the checkout on this Next.js: the dev server writes to
  `.next/dev`, which a build keeps (`working-practices.mdc` §4).
- `pnpm check:unused` (knip) exits with an error on a fresh template-derived app: it lists the template's unused
  dependencies, the `_shared` helpers the app does not use and a few re-export shims. Read its output for the
  files and exports this phase added; do not chase a clean exit.
- No test may need the tunnel or a database: the suite runs in CI. Test the definition, the label helpers and
  the components with mocks, as in phase 1.
- Nothing ran migrations in this step. If a check wants a database (`pnpm dev` for a browser look), the shared
  database rules apply again.
- When phase 2 is done, tell the developer what phase 3 will change (`phase-3.md`). Do not start it.
