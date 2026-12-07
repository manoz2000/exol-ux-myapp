# Phase 3: the assistant

Four steps, one commit each. The app gets wayvo-rs (embeddings) and an AI model provider, a Command Center domain
that answers questions about the app's own tables, and the page assistant ("Ask AI") on its pages. Run the steps
as `SKILL.md` says: show the prompt, do the work, verify, show the result, commit, stop.

Phase 3 starts from a finished phase 2 (all five steps, checks passing, the app in its schema in the shared `ux`
database). Each step has the same parts as in `phase-1.md`: **Ask for**, **Prompt**, **Sample**, **Done when**,
**Commit** and **Gotchas**.

The sample's values: wayvo-rs on port `8790`; models through OpenRouter (Claude Haiku 5.5 for `chat-default`,
`fast` and `extract`, Claude Sonnet 5.5 for `smart`), on the managed configuration of the AI Models page (a key
in `.env` is the other supported way, and gives the same roles); the domain "Inbound" (slug `inbound`, icon
`Truck`) over the tables `inbound_shipment` and `inbound_shipment_line`, for `admin` and `app_admin`, page routes
`/inbound/**`; the page assistant on `/inbound/shipments` and `/inbound/shipments/<id>`. The finished sample is the
repository `greenbox-software/exol-ux-sample`, tag `phase-3`; if the developer has a checkout, its files are the
worked example (ask where it is; do not assume a path). The tag was built on core 2.18.4, with an embedding
script of the app's own; the sample's `main` uses core 2.18.5's `pnpm wayvo cc:embed` instead, as this file does.
The rule for all of this phase is core's `.cursor/rules/command-center-pattern.mdc`: read it first.

| # | Step | Sample commit message |
|---|---|---|
| 1 | wayvo-rs and the model provider | wayvo-rs and model provider: docs and checks |
| 2 | A Command Center domain | Command Center domain: Inbound |
| 3 | The page assistant | Page assistant on the shipments list and detail page |
| 4 | Tests, checks and docs | Tests, checks and docs for phase 3 |

## What the sample observed, and what varies

Every result in this file was observed in the sample on 1 December 2026, on core 2.18.4, with a funded provider
under the managed configuration: the natural-language search, Command Center's answers, the page assistant's
answers and its two actions. The numbers are those of the sample's seed on that day.

What will differ for the developer, and is not a failure:

- **The wording.** A model phrases an answer differently each time. Check the numbers and the rows, not the
  sentences.
- **Side remarks.** The numbers the sample checked matched SQL, but one answer added a remark that ranked a
  volume wrongly. Compare every number the developer will rely on with SQL, in their own database.
- **The seed's dates** move with the day the migration ran, so "past due" counts differ. Take today's number
  from SQL.
- **Small values.** The sample typed "PO-12345"; whether the form gets `PO-12345` or `12345` follows what the
  user typed.
- **Latency** in the sample: natural-language search 3 to 5 seconds; a Command Center answer with a table 12 to
  14 seconds (three model steps: `getTableSchema`, `queryDatabase`, `renderTable`); the page assistant 6 to 8
  seconds for an action or an answer from the page's facts, about 14 with a query. About $0.035 for 29 model
  calls.

Never tell the developer a model check passed because this file says what the answer was. Run it, read the
answer, compare.

## Rules of this phase

These are decided. Do not reopen them, and do not work around them.

- **The model key is the developer's, and you never handle it.** Never type, paste, print or ask for an API key
  in the chat. Never write one into `.env`, a prompt, a commit, a doc or a screenshot. Never enter one into the AI
  Models admin page, even when the browser is open and the developer offers to dictate it: the developer types it
  there. To learn whether a key is set, count the line and nothing more
  (`grep -c '^OPENROUTER_API_KEY=.' .env` prints `1` or `0`). Never `cat` or `grep` the value, and never print the
  process environment of the dev server.
- **`WAYVO_RS_TOKEN` is a secret too.** The developer generates it into `.env`. Write it there yourself only when
  the developer asks, straight into the file, never through the chat
  (`printf 'WAYVO_RS_TOKEN=%s\n' "$(openssl rand -hex 32)" >> .env`).
- **The shared database is still shared.** Phase 2's rule holds: before `pnpm dev` or `pnpm migrate`, say which
  database and schema `.env` names, list the pending migrations, and ask. Every time.
- **One write outside a migration is part of this phase:** `pnpm wayvo cc:embed` in step 2. A migration cannot
  reach wayvo-rs, so the command fills the `embedding` column of the domain's seeded rules and examples, only
  where it is NULL, and writes nothing else. Say that before the first run and ask. Nothing else changes rows
  outside a migration.
- **A failing model call is diagnosed, not guessed at.** The user sees a general message; the HTTP status and
  the provider's code are in the server log and in `wv_ai_invocations.error` (step 1). Read them before
  changing code or `.env`.
- **Say the queries are read-only, not the agent.** No prompt, the agent's or a domain's, says the agent is
  read-only or "cannot create" records: core does not override the app's own words, and the page assistant then
  refuses to open a form. Say that it never saves or changes data itself and that it runs a page action when
  the page offers one (steps 2 and 3).
- **The domain names no schema.** Not the app's own and never another app's: table names are bare (step 2).

---

## Step 1. wayvo-rs and the model provider

**Goal**: `pnpm dev` runs the vendored wayvo-rs beside Next.js, the app has a model provider, and one real
natural-language search works. One part is done by the developer by hand; then one prompt. The commit is docs
only.

**Ask for**: whether Rust (rustup) and the gcloud CLI are installed and signed in; a free port for wayvo-rs when
several apps run side by side (default `8787`); which way the model provider is configured (a key in `.env`, or
the AI Models admin page); the list page to try the search on. Do not ask for the key.

**By hand first: the developer does this, you guide.** Say what each part is for and wait for the developer to
report it done.

1. **Tools.**
   - Rust through [rustup](https://rustup.rs). `wayvo-rs/rust-toolchain.toml` pins the version; rustup fetches it
     on the first build.
   - The gcloud CLI, signed in twice: `gcloud auth login` (the tunnel) and
     `gcloud auth application-default login` (wayvo-rs reads the bucket with Application Default Credentials).
2. **`.env`.** These lines are new; the rest stays.

   ```text
   WAYVO_RS_EMBEDDED=1
   WAYVO_RS_PORT=<a free port; leave out for 8787>
   WAYVO_RS_TOKEN=<openssl rand -hex 32>
   WAYVO_RS_PG_TLS_PIN_SHA256=<the app database's certificate fingerprint>
   ```

   - `WAYVO_RS_TOKEN`: without it `pnpm dev` makes up a new token at every start, known only to the two processes
     it starts, and step 2's `pnpm wayvo cc:embed`, run from a second terminal, is refused.
   - `WAYVO_RS_PG_TLS_PIN_SHA256`: wayvo-rs always verifies the database's certificate, and through the tunnel
     (`DB_SSLMODE=no-verify`) no CA vouches for it. With the tunnel open (the developer's own, as in phase 2, or
     a running `pnpm dev`):

     ```bash
     openssl s_client -starttls postgres -connect 127.0.0.1:15432 </dev/null 2>/dev/null \
       | openssl x509 -noout -fingerprint -sha256
     ```

     The value is what follows `Fingerprint=`; colons and upper case are accepted. Without the pin `pnpm dev`
     warns, and wayvo-rs refuses the certificate.
   - `KB_BUCKET` and `GOOGLE_CLOUD_PROJECT` are there since phase 1, step 3: wayvo-rs reads them too.
3. **The model provider, one of two ways.** Either way the account needs **credits**: a key without them is
   accepted and every call then fails.
   - **A key in `.env` (code configuration).** The developer adds `OPENROUTER_API_KEY=<their key>`.
     `src/lib/server/init/server-config.ts` calls core's `configureOpenRouterModels`, which reads it on the first
     AI request. Only when the key's workspace is tied to a region, also
     `OPENROUTER_BASE_URL=https://us.openrouter.ai/api/v1` (the host the provider's 403 names).
   - **The AI Models admin page (managed configuration, stored encrypted in the database).** The developer signs
     in as an admin (the page needs `core.aiModels.manage`, which core grants to `admin`) and opens
     Administration → Integrations → AI Models (`/admin/integrations/ai-models`). The header reads "Code
     configuration in force". Then, in this order:
     1. Tab **Connections** → **Add connection**: a name, the provider OpenRouter, the credential "Enter a
        credential (stored encrypted)" (or "Use the deployment credential", which reads `OPENROUTER_API_KEY` from
        the server's environment) → **Test** → save.
     2. Tab **Models** → **Add model**, twice: `anthropic/claude-haiku-5.5` and `anthropic/claude-sonnet-5.5`,
        each with Tool calling, Structured output and Show in model picker.
     3. Tab **Assignments**: Chat default, Fast and Extract → Haiku; Smart → Sonnet; Picker default → Haiku →
        **Save assignments**.
     4. **Use managed configuration**, confirm, then **Reload**. The header must now read "Managed
        configuration in force · this server serves it".

     Until that button is pressed nothing changes: the header still says "Code configuration in force" and the
     app keeps using the `.env` key (or fails without one), although the connection, the models and the
     assignments are all there. This happened in the sample and is easy to miss. "Return to code configuration"
     goes back. With the managed configuration in force, `OPENROUTER_API_KEY` is not needed in `.env`; the sample
     removed it. A connection's endpoint must be one `config/default.yml` lists under `ai.allowedEndpoints`. You
     may read this page in the browser to report its header and the assignments. You never type into its
     credential field.
4. **Nothing to start yet.** The prompt starts the app.

**Prompt**

```text
My .env now has WAYVO_RS_EMBEDDED=1, <a WAYVO_RS_PORT, >the Postgres certificate pin and <OPENROUTER_API_KEY | nothing for the models: the managed configuration on the AI Models page is in force>. Check that wayvo-rs is up and that the models are configured, without printing any secret: call wayvo-rs health, tell me which models the app uses for chat, fast, smart and extract, and try a natural-language search on the <things> list. Then update README.md and AGENTS.md: what wayvo-rs is for, how pnpm dev runs it, and which features need it.
```

**Sample**

```text
My .env now has WAYVO_RS_EMBEDDED=1, a WAYVO_RS_PORT, the Postgres certificate pin and OPENROUTER_API_KEY. Check that wayvo-rs is up and that the models are configured, without printing any secret: call wayvo-rs health, tell me which models the app uses for chat, fast, smart and extract, and try a natural-language search on the shipments list. Then update README.md and AGENTS.md: what wayvo-rs is for, how pnpm dev runs it, and which features need it.
```

Result: `AGENTS.md`, `README.md` and `env.example.txt`. `GET http://127.0.0.1:8790/health` answered
`{"embed":"ready","utils":"ready","db":"ready"}`. The first build took about a minute with a warm cargo cache.
On `/inbound/shipments`, "J.B. Hunt shipments arriving this week" gave the chips "Carrier is J.B. Hunt" and
"Expected arrival is this week" and 5 rows (SQL: 5), in 4.2 seconds. Typed next without clearing, "in transit
shipments for Delta Electronics" added "Status is In Transit" and "Partner is Delta Electronics" to those chips.

The sample first ran this prompt with the key in `.env`, on an account without credits: the search answered
"not available", and the reason was read as described below. The developer then set up the managed
configuration with a funded provider, and the search above is from that.

**How**

1. Check the setup without reading a value: `grep -c` for each of `WAYVO_RS_EMBEDDED=1`, `WAYVO_RS_TOKEN=.`,
   `WAYVO_RS_PG_TLS_PIN_SHA256=.` and, for the key way, `OPENROUTER_API_KEY=.`; read the `WAYVO_RS_PORT` line
   (a port is not a secret). `cargo --version` must answer. If something is missing, stop: the manual part is not
   done.
2. The shared-database check, then `pnpm dev` (no migration should be pending; if one is, list it and ask). With
   the flag on, `scripts/dev.mjs` on a first start downloads the embedding model (nomic-embed-text-v1.5, about
   0.5 GB) into `wayvo-rs/model` and PDFium into `wayvo-rs/lib`, runs `cargo build --release --bin wayvo-rs` (a
   minute or more the first time; quick afterwards), starts wayvo-rs on `127.0.0.1:<port>` and hands
   `WAYVO_RS_URL` and `WAYVO_RS_TOKEN` to `next dev`. Its lines carry the `[wayvo-rs]` prefix.
3. Health needs no token: `curl -s http://127.0.0.1:<port>/health`. All three must be `ready`. `db` not ready
   usually means the pin is missing or wrong (the `[wayvo-rs]` log says so).
4. The models:
   - code configuration: read `configureModelRegistry` in `src/lib/server/init/server-config.ts` and core's
     `node_modules/@wayvo-ai/core/src/lib/chat/ai/configure-models-openrouter.ts`. With no options beyond
     `appName`: `chat-default`, `fast` and `extract` are `anthropic/claude-haiku-5.5`, `smart` is
     `anthropic/claude-sonnet-5.5`, and the chat's picker offers both, Haiku first;
   - managed configuration: read the header ("Managed configuration in force") and the Assignments tab of the
     AI Models page in the browser. A header that still says "Code configuration in force" means the last click
     is missing: tell the developer.
5. The search: in a real browser, signed in, open the list, leave the filter bar in natural-language mode, type
   one sentence that names two things the list can filter on, and press Enter. Read the chips. Clear the chips
   before a second sentence, or it refines the first.
6. Update the docs (below), and `env.example.txt` if it lacks `WAYVO_RS_PORT`, `WAYVO_RS_TOKEN` or
   `OPENROUTER_BASE_URL` (the template has them; an app copied earlier may not).

**When a model call fails.** The page says "Plain-English search is not available right now. Try again later,
or use the filter builder."; the chat says "An error occurred.". The reason is in three places
(`command-center-pattern.mdc`, "When a model call fails"):

- **On screen, in development only**, the message ends with "Development only: … See the server log;
  wv_ai_invocations.error has the stored error; Test on the AI Models page repeats the call.", with the HTTP
  status and the provider's code.
- **The dev server's log**, one line per failed call: `[AI] model call failed (source …, provider …, model …):
  the provider answered HTTP <status> (code <code>). …`.
- **The app database**, every call, failed or not (a read-only query, with the schema written out):

  ```sql
  SELECT created_at, source, model_id, error
    FROM <schema>.wv_ai_invocations
   ORDER BY created_at DESC LIMIT 5;
  ```

  `source` is `smart_search_nl_parse` for the search and for the page assistant's filter action; `chat` for each
  model step of a Command Center or page-assistant turn (one row per step, with `tool_names`); the same turn
  also writes a `title` and a `memory_extraction` row. `provider` is `openrouter` under both configurations.

What `error` holds depends on the configuration. With the key in `.env` (the code configuration) it is the
error's message, redacted. Under the managed configuration it is the status and the provider's code only (for
example `the provider answered HTTP 401 (code invalid_api_key)`): for the provider's own words the developer
presses **Test** on the connection on the AI Models page.

What the statuses usually mean: 401, a wrong key; 402, an account without credits; 403, a model the key may not
use, or a key tied to a region used on the global host (set `OPENROUTER_BASE_URL` to the host the provider
names). A key that is not set at all (code configuration) reads "OPENROUTER_API_KEY environment variable is
required", and a dev server started before `.env` changed has to be restarted. Tell the developer what you
found. Topping up, replacing the key and the admin page are theirs.

**What the docs must now say**: what wayvo-rs is (a vendored Rust service that makes embeddings with a local
model) and how `pnpm dev` runs it (the flag, the port, the token, the pin, what the first start downloads and
builds, `pnpm dev:next` runs neither it nor the tunnel); where the models come from and which model serves which
role; which features need what (the table below); how to diagnose a failing call. The `.env` example names the
variables and leaves the key and the token empty.

| Feature | wayvo-rs | A model |
|---|---|---|
| Natural-language search on a list | no | yes (`fast`) |
| Command Center chat and the page assistant | yes | yes |
| `pnpm wayvo cc:embed` (a seeded domain's embeddings); saving a business rule or example query in Settings | yes | no |
| Lists, forms, export, admin pages | no | no |

**Done when**: `cargo --version` answers; the dev server log shows wayvo-rs built and started; `/health` answers
`ready` three times; you have named the model of each role, and which configuration is in force, without
printing a key; **one real natural-language search on the list produced filter chips**, and the rows left equal
a SQL count for the same condition (the sample: 5 and 5); `README.md`
and `AGENTS.md` say the above and hold no key and no token (search the diff for `KEY=` and `TOKEN=` followed by a
value). If the search answers "not available", the step is **not** done: read the reason (the message's
"Development only" ending, the server log line, `wv_ai_invocations.error`), tell the developer, and wait. Do not
go on to step 2 on health alone.

**Commit**: "wayvo-rs and model provider: docs and checks" (`AGENTS.md`, `README.md`, and `env.example.txt` if it
changed; never `.env`).

**Gotchas**

- Without `cargo`, `pnpm dev` warns ("cargo is not installed … starting Next.js alone") and the app starts with
  no wayvo-rs. Nothing else tells you: check `/health`.
- Without wayvo-rs every Command Center and page-assistant message fails ("The embedding service is not
  available …"): the agent has memory on, and memory, rule, example and knowledge-base retrieval embed the
  question. Natural-language search needs only the `fast` model, so it can work while the chat cannot, and the
  other way round.
- A key without credits passes boot: the key is read on the first AI request, which then fails with HTTP 402.
  A deployed app shows its user only the general message; in development the message ends with the status.
- `OPENROUTER_BASE_URL` is read by core for every OpenRouter call. Leave it unset unless the provider's error
  names another host.
- Once it has started wayvo-rs, `pnpm dev` passes `WAYVO_RS_URL` and `WAYVO_RS_TOKEN` to `next dev` in its
  environment, which wins over `.env`: a `WAYVO_RS_URL` line in `.env` is then ignored.
- Two apps on one machine cannot share port 8787: give each a `WAYVO_RS_PORT`.
- `wayvo-rs/model`, `wayvo-rs/lib` and `wayvo-rs/target` are downloaded or built, and ignored by git. Check
  `git status` after the first start.
- A template older than this phase describes wayvo-rs in its README as a separate service on
  `localhost:8787`. The embedded flow replaces that paragraph.
- **"Use managed configuration" must be pressed, then Reload.** Connections, models and assignments alone change
  nothing: the app stays on the code configuration until the header reads "Managed configuration in force".
  Once it is, the key in `.env` serves no role (unless a connection uses "Use the deployment credential") and
  is only what "Return to code configuration" goes back to. Say which of the two is in force in the docs.
- **A second natural-language query refines the chips already there**: core sends the current chips to the
  model, the page's default chip included. Clear them to start over. No per-user search-mode preference is
  stored.
- To run the app on another port (the sample used 3100), set `PORT` and `APP_URL` to the same port
  (`PORT=3100`, `APP_URL=http://localhost:3100`). `pnpm dev` stops before starting anything when a local
  `APP_URL` and the dev port differ; with no `PORT` it takes the port from `APP_URL`. `DEV_CHECK_APP_URL=0`
  skips the check (a local proxy).

---

## Step 2. A Command Center domain

**Goal**: Command Center has a domain for the app: who may use it, what it knows about the app's tables, the
business terms as rules, and example questions with SQL. Seeded by one hand-written migration that an
administrator's later edits survive; core's `pnpm wayvo cc:embed` then fills the embeddings.

**Ask for**: the domain's name, slug and icon (a lucide icon name); the roles that may use it; the page routes
it belongs to (`/<group>/**`); the tables to describe (the app's own, already in the schema) and what each column
means in the business's words, with the synonyms people use; the status values and what each means; the derived
terms the pages already compute ("open", "past due"), stated exactly as the pages do; a greeting; five suggested
questions; five example questions, each with the answer the developer expects today; which pages will let the
assistant fill a form or the filters (step 3), so the base prompt can say so. For the sample, use the sample's
values.

**Prompt**

```text
Add a Command Center domain for <things> with a hand-written migration: domain "<Name>" (slug <slug>, icon <Icon>) for <roles>, page routes <routes>, a base prompt that explains the tables <table> and <table>, the status values and what <derived term> means, and says that the assistant never saves or changes a <thing> itself but runs a page action when the page offers one, a greeting and five suggested questions; one domain schema describing <the tables> (column descriptions, status values, synonyms like <synonym>, the <child>-to-<parent> relationship); and five business rules and five example questions with SQL. Use fixed ids and upserts that do not overwrite an admin's later edits. Do not put the schema name of other apps anywhere. Run it on my database, then fill the embeddings with `pnpm wayvo cc:embed`, and show me the domain answering one question in Command Center.
```

**Sample**

```text
Add a Command Center domain for inbound shipments with a hand-written migration: domain "Inbound" (slug inbound, icon Truck) for admins and app admins, page routes /inbound/**, a base prompt that explains the two tables sample.inbound_shipment and sample.inbound_shipment_line, the status values and what past due means, and says that the assistant never saves or changes a shipment itself but runs a page action when the page offers one, a greeting and five suggested questions; one domain schema describing both tables (column descriptions, status values, synonyms like ASN, the line-to-shipment relationship); and five business rules and five example questions with SQL. Use fixed ids and upserts that do not overwrite an admin's later edits. Do not put the schema name of other apps anywhere. Run it on my database, then fill the embeddings with `pnpm wayvo cc:embed`, and show me the domain answering one question in Command Center.
```

This is the prompt as it is given today. The sample ran it on core 2.18.4 with two differences: it said "then
fill the embeddings through wayvo-rs", and the sample wrote a script of its own for that, before core had the
command; and it had no clause about page actions (below).

Result: `migrations/20261201_cc_inbound_domain.sql` (1 domain, 1 schema, 5 rules, 5 examples; running it again
changes 0 rows) and `src/lib/common/cc/inbound-domain.ts` (the fixed id and slug). Every seeded SQL statement
ran (about 2 seconds each through the tunnel), and a table outside the domain was refused. Embeddings: 5 + 5
rows, 768 dimensions; a second run embedded 0 (observed with the sample's own script, which
`pnpm wayvo cc:embed` has since replaced). `/command-center` showed the Inbound card; `/command-center/inbound`
the greeting "Ask about inbound shipments", five suggestion chips and the model picker. The "Past due" chip
answered 4 shipments (ASN-100241, -100245, -100247, -100248) with "Rules applied: Past due shipment", in 14.3
seconds; "Which partner has the most open shipments?" answered Cascade Home Goods, 6, with "Rules applied: Open
shipment", in 11.7 seconds. Both equal SQL.

Without the clause about page actions, the sample's first base prompt ended "You are read-only: you cannot
create, change or cancel a shipment." In step 3 the page assistant then refused to open the Add shipment form:
an explicit sentence in a prompt wins over what the page offers. The sample fixed it with a follow-up migration,
`migrations/20261201_cc_inbound_domain_page_actions.sql` (below). Write the paragraph right the first time.

The migration's head. The prompt names the tables with the schema; the file does not:

```sql
-- requires-feature: commandCenter
-- Migration: 20261201_cc_inbound_domain.sql
--
-- Table names are written bare on purpose. Command Center reads a bare name in a domain schema as a table in the
-- app's own schema (the database's current_schema(), the first schema DB_SEARCH_PATH names) …
-- AFTER APPLYING: run `pnpm wayvo cc:embed --domain inbound` (needs wayvo-rs). The rules and examples below are
-- inserted with NULL embeddings, and retrieval skips a row until it has one.

DO $guard$
BEGIN
  IF EXISTS (SELECT 1 FROM cc_domains
              WHERE slug = 'inbound' AND domain_id <> '0199a5a0-0000-7000-8000-00000000d001'::uuid) THEN
    RAISE EXCEPTION 'cc_inbound_domain: a Command Center domain with slug "inbound" already exists under another domain_id. …';
  END IF;
END
$guard$;
```

(The sample's applied file names its old script in that comment; an applied migration is never edited.)

The domain row, with the guarded upsert every statement in the file ends with:

```sql
INSERT INTO cc_domains (
  domain_id, name, slug, description, icon, allowed_roles, page_routes, base_prompt, tool_ids, is_active, sort_order,
  org_id, mcp_exposed, chat_greeting_headline, chat_greeting_subline, chat_suggestions,
  created_at, created_by, updated_at, updated_by
) VALUES (
  '0199a5a0-0000-7000-8000-00000000d001', 'Inbound', 'inbound', $desc$…$desc$, 'Truck',
  ARRAY['admin', 'app_admin']::text[], ARRAY['/inbound/**']::text[],
  $prompt$You answer questions about inbound shipments: … $prompt$,
  '{}', true, 1, NULL, false,
  $head$Ask about inbound shipments$head$, $sub$What is on the way, what is late, and what has been received.$sub$,
  $suggestions$[ { "label": "Past due", "text": "How many shipments are past due, and which ones?" }, … ]$suggestions$::jsonb,
  now(), 'system', now(), 'system'
)
ON CONFLICT (domain_id) DO UPDATE SET
  name = EXCLUDED.name, /* … every seeded column … */ updated_at = now()
WHERE cc_domains.updated_by = 'system'
  AND (cc_domains.name, /* … */ cc_domains.chat_suggestions)
      IS DISTINCT FROM (EXCLUDED.name, /* … */ EXCLUDED.chat_suggestions);
```

`cc_domain_schemas` takes `tables`, `views` and `relationships` as JSON (one table: `name`, `description`,
`columns` with `name`, `type`, `description`, and where they apply `isPrimaryKey`, `isForeignKey` + `foreignKey`,
`nullable`, `enumValues`, `synonyms`, `sampleValues`) and `query_guidelines` as text; the same upsert on
`schema_id`. A rule and an example, whose upserts also clear the embedding when the text changed:

```sql
INSERT INTO cc_business_rules (
  rule_id, domain_id, schema_id, scope, scope_target, term, definition, sql_expression, synonyms,
  predicate_columns, priority, status, source, is_active, created_at, created_by, updated_at, updated_by,
  approved_by, approved_at, test_question, test_expected_sql
) VALUES (
  '0199a5a0-0000-7000-8000-000000000101', '<domain id>', '<schema id>', 'table', 'inbound_shipment',
  $term$Open shipment$term$,
  $def$An open shipment is one that is not finished: status Scheduled, In Transit, Arrived or Receiving. …$def$,
  $expr$status IN ('Scheduled', 'In Transit', 'Arrived', 'Receiving')$expr$,
  ARRAY['open shipments', 'open ASNs', 'active shipments']::text[], ARRAY['status']::text[],
  100, 'approved', 'admin', true, now(), 'system', now(), 'system', 'system', now(),
  $tq$How many open shipments does each facility have?$tq$,
  $tsql$SELECT facility, COUNT(*) AS open_shipments FROM inbound_shipment WHERE status IN (…) GROUP BY facility ORDER BY open_shipments DESC$tsql$
)
ON CONFLICT (rule_id) DO UPDATE SET
  term = EXCLUDED.term, definition = EXCLUDED.definition, /* … */ embedding = NULL, updated_at = now()
WHERE cc_business_rules.updated_by = 'system'
  AND (cc_business_rules.term, /* … */) IS DISTINCT FROM (EXCLUDED.term, /* … */);

INSERT INTO cc_example_queries (
  example_id, domain_id, schema_id, question, sql, status, source, is_active,
  created_at, created_by, updated_at, updated_by, approved_by, approved_at
) VALUES (
  '0199a5a0-0000-7000-8000-000000000201', '<domain id>', '<schema id>',
  $q$How many shipments are past due, and which ones?$q$,
  $sql$SELECT shipment_number, partner_name, facility, carrier, status, expected_arrival,
       CURRENT_DATE - expected_arrival AS days_past_due
  FROM inbound_shipment
 WHERE expected_arrival < CURRENT_DATE AND status NOT IN ('Completed', 'Cancelled')
 ORDER BY expected_arrival, shipment_number$sql$,
  'approved', 'admin', true, now(), 'system', now(), 'system', 'system', now()
)
ON CONFLICT (example_id) DO UPDATE SET
  schema_id = EXCLUDED.schema_id, question = EXCLUDED.question, sql = EXCLUDED.sql, embedding = NULL, updated_at = now()
WHERE cc_example_queries.updated_by = 'system'
  AND (cc_example_queries.schema_id, cc_example_queries.question, cc_example_queries.sql)
      IS DISTINCT FROM (EXCLUDED.schema_id, EXCLUDED.question, EXCLUDED.sql);
```

The base prompt's last paragraph, as the sample has it after its fix:

```text
## Boundaries
You never save, change or cancel a shipment yourself, and your queries only read. When the user asks to add a shipment or to filter the list and the page offers a page action for it, run that action: it fills the page's own form or search, and the user reviews and saves. Otherwise point the user to the Inbound shipments page.
```

And the follow-up migration that put it there, the shape of a one-paragraph change to a seeded prompt:

```sql
-- requires-feature: commandCenter
UPDATE cc_domains
   SET base_prompt = replace(base_prompt, $old$You are read-only: you cannot create, …$old$, $new$You never save, change or cancel …$new$),
       updated_at = now()
 WHERE domain_id = '0199a5a0-0000-7000-8000-00000000d001'
   AND updated_by = 'system'
   AND position($old$You are read-only: you cannot create, …$old$ in base_prompt) > 0;
```

The embeddings, after the migration (`command-center-pattern.mdc`, "Embeddings after a seed"):

```bash
pnpm wayvo cc:embed --check --domain inbound   # only counts the rows without an embedding; exit 1 when any; no wayvo-rs needed
pnpm wayvo cc:embed --domain inbound           # embeds them through wayvo-rs
```

The command embeds what core embeds when an administrator saves the same row in Settings (a rule: term,
definition and synonyms; an example: its question), writes only the `embedding` column, so the guarded upserts
keep working, and is safe to run again. Without `--domain` it covers every domain in the app's schema; `--all`
embeds every row again. It needs the database, wayvo-rs (`WAYVO_RS_URL`, or `WAYVO_RS_EMBEDDED=1` with
`WAYVO_RS_PORT`) and a fixed `WAYVO_RS_TOKEN`, and says which is missing. The template's `scripts/wayvo.ts`
builds `DATABASE_URL` from the `DB_*` values and checks the target first, as `pnpm migrate` does. The app writes
no script for this.

**How**

1. Read before you write: the tables' columns (the phase 1 migration, or `information_schema.columns` in the
   app's schema), the status values (the DataSource's type), and how the pages compute each derived term (the
   sample: the past-due flag of `InboundShipmentDS`). A rule states a term exactly as the pages do, or the
   assistant and the page disagree.
2. Write every example's SQL and every rule's `test_expected_sql`, and run each one read-only against the
   database with the tables written bare (the app's schema is first in the search path). Note each result: these
   are the numbers the domain's answers are checked against. One `SELECT` each, only the domain's tables.
3. Draft the whole file, then create it with `pnpm exec tsx scripts/migrate add cc_<slug>_domain` and fill it in
   one go. Put `-- requires-feature: commandCenter` on the first line, above the header the script wrote. Fixed
   ids: any UUIDs, written once and never changed; keep the domain's id and slug in one module
   (`src/lib/common/cc/<slug>-domain.ts`) for the page assistant and the tests.
4. State the database and schema, name the one pending file, say it writes rows into core's `cc_*` tables in the
   app's schema and nothing else, and ask before `pnpm migrate`.
5. Read it back: the counts in the four tables for the domain's id; `allowed_roles` and `page_routes`.
6. The embeddings. `pnpm wayvo cc:embed --check --domain <slug>` counts the rows that lack one (it reads only).
   Then, with `pnpm dev` running (the tunnel and wayvo-rs), say what the command writes and ask, and run
   `pnpm wayvo cc:embed --domain <slug>` from a second terminal. Read back:

   ```sql
   SELECT count(*), count(embedding), min(vector_dims(embedding))
     FROM <schema>.cc_business_rules WHERE domain_id = '<domain id>';   -- and cc_example_queries
   ```

7. In the browser: `/command-center` lists the domain; its page shows the greeting, the chips and the model
   picker. Ask one of the example questions and compare the answer with the number from 2. The answer names the
   rules it applied ("Rules applied: …"). Retrieval can also be read back: `usage_count` and `last_used_at` rise
   on the rules and examples a chat retrieved, and `cc_rule_application_events` gets a row per rule applied.

**Done when**: the migration applied and the counts are what the file seeds (the sample: 1, 1, 5, 5); a second
run of the file's statements changes 0 rows (run them once more inside a transaction you roll back, after asking,
or trust the test of step 4 and say which); every seeded SQL statement runs; every rule and example has an
embedding of 768 dimensions and `pnpm wayvo cc:embed --check --domain <slug>` exits 0 (no row without an
embedding); the domain's card, greeting and chips
show at 1440 × 900 and 390 × 844 for a user in `allowed_roles`; **one question asked in Command Center is
answered with the number SQL gives**, naming the rule it applied. The sample, on its seed that day: "How many
shipments are past due, and which ones?" → 4 (ASN-100241, -100245, -100247, -100248); "Which partner has the most
open shipments?" → Cascade Home Goods, 6. A seed's dates move with the day it ran, so take the number from SQL
today, not from this line. If the chat answers "An error occurred.", read the reason (step 1) before anything
else; `pnpm typecheck` and `pnpm test --run` pass.

**Commit**: "Command Center domain: `<Name>`" (the migration and the ids module).

**Gotchas**

- **Bare table names.** A bare name in a domain schema means a table in the app's own schema
  (`current_schema()`). Core accepts the model's SQL only when every table it reads is in the domain's schemas
  ("Table … is not available in this domain" otherwise), rewrites each reference to `<schema>.<table>` and runs
  it with `search_path = pg_catalog`. So the file names no schema and works whatever the app's schema is called.
  The developer's prompt may say `sample.inbound_shipment`; the migration still writes `inbound_shipment`.
- **`allowed_roles` empty means nobody**, not everybody. `tool_ids` `'{}'` means every tool; a non-empty list is
  an allowlist (name `runMetric` in it to keep metrics, `pageActions` to keep page actions).
- **A role in `allowed_roles` is not enough.** The chat and the Ask AI button also need `core.ccDomains.use`
  (and `core.chatRecords.use`), which core's own migrations grant to `admin`, `command-center-admin` and
  `command-center-user`. Do not grant a `core.*` key to `app_admin` (or any core role) from an app migration:
  under the app's id the row is inert, Admin → Permissions lists it as invalid, and `pnpm wayvo grants:new`
  prints a note about it. An app admin who is not an admin gets Command Center by also holding
  `command-center-user`, given under Admin → Users.
- **Guarded upserts.** `ON CONFLICT (<id>) DO UPDATE … WHERE <table>.updated_by = 'system' AND (…) IS DISTINCT
  FROM (…)`: a row an administrator edited in Command Center → Settings is left alone, and an unchanged row is
  not touched (so a re-run changes 0 rows and keeps the embeddings).
- **To change the seed later, write a new migration.** For one paragraph of a prompt, a guarded
  `UPDATE … SET base_prompt = replace(…) WHERE updated_by = 'system'` is enough (the sample's follow-up). For
  more, copy the file under a new name, change it, keep the ids: the upserts update the same rows, and a changed
  rule or example gets `embedding = NULL`, so run `pnpm wayvo cc:embed` again.
- **Never write "you are read-only" or "you cannot create" (or "point the user to the page") in the base
  prompt.** The domain's prompt is also what the page assistant reads, and an explicit sentence there wins: it
  refuses "create a …" instead of opening the page's form. Write: it never saves or changes a record itself, its
  queries only read, and when the page offers a page action for the request it runs it, and the user reviews
  and saves.
- **A model can add a wrong side remark** to a right answer (one mis-ranked a volume). Check the numbers.
- **Migration order.** A new app file whose name sorts before one already applied is refused by `pnpm migrate`
  (`20261201_cc_…` sorts before `20261201_inbound_…`). A feature-gated file is exempt, and this file needs
  `-- requires-feature: commandCenter` anyway: keep it in the leading comment block, on the first line.
- **A rule or example without an embedding is never retrieved** (`embedding IS NOT NULL` in core's retrieval).
  The domain looks complete in Settings and answers as if it had no rules. `pnpm wayvo cc:embed --check` is the
  test, in every environment the migration ran in.
- **`pnpm wayvo cc:embed` needs `WAYVO_RS_TOKEN` fixed in `.env`** (step 1) and the `pnpm dev` that was started
  with it. "wayvo-rs … refused the token (HTTP 401)" means the running wayvo-rs has another token: restart
  `pnpm dev`. A row edited while the command ran is reported as "skipped (changed while this ran: run it
  again)".
- **Suggestions are `{ label, text }`**: the chip shows the label and sends the text.
- **"Today" is the user's day.** Core gives the model the date in the user's time zone and tells it to prefer
  date literals over `CURRENT_DATE`; say the same in the base prompt and the rules. The seeded SQL keeps
  `CURRENT_DATE` only so that it stays runnable as written.
- **Totals on the parent, lines in a CTE.** When the header row already holds the sum of its lines, say so in
  `query_guidelines`, or a join counts the header's quantity once per line.
- No migration here creates a schema, an extension or a table: the file only writes rows into `cc_domains`,
  `cc_domain_schemas`, `cc_business_rules` and `cc_example_queries`.

---

## Step 3. The page assistant

**Goal**: the "Ask AI" launcher on the app's pages. Each page tells the assistant which domain it belongs to,
what it shows, what to suggest and the facts of the moment; on a list, the assistant can also set the filters
and open the add form filled in. It never saves.

**Ask for**: the pages (a list, a detail page); for each a one-paragraph summary, three suggested questions and
the facts worth stating (a list: the active filters, the KPI card that is on, the counts; a detail page: the
record's number and status); on the list, whether the assistant may fill the filters, the new-record form (which
fields, and a hint: allowed values, date format, what never to invent) and the open record.

**Prompt**

```text
Turn on the page assistant for the <Things> list and the <thing> detail page: declare each page to Command Center with the <slug> domain, a one-paragraph summary of what the page shows, three suggested questions, and facts the assistant should know (<the list's facts>; <the detail page's facts>). On the list, also let the assistant fill the filters and the new-<thing> form through PageLayoutTemplate's pageAssistant prop.
```

**Sample**

```text
Turn on the page assistant for the Inbound shipments list and the shipment detail page: declare each page to Command Center with the inbound domain, a one-paragraph summary of what the page shows, three suggested questions, and facts the assistant should know (the active filters and KPI card on the list; the shipment number and status on the detail page). On the list, also let the assistant fill the filters and the new-shipment form through PageLayoutTemplate's pageAssistant prop.
```

Result: `src/app/(secure)/(app)/_shared/hooks/use-page-assistant.ts`, `inbound/shipments/lib/page-assistant.ts`
and both `page-content.tsx`. The launcher (a round button, bottom right) appeared on `/inbound/shipments` and on
the detail page, and not on `/inventory/items`, at both sizes. The panel read "Looking at: Inbound shipments ·
3 facts" with the chips Past due here / Biggest arrivals / Show in transit; on the detail page "Shipment ·
10 facts" with Received by line / Is it late? / Same partner. The request the panel posts carried the domain,
the summary, the facts and the actions `filterInboundShipment` and `openNewInboundShipmentForm`.

On the list filtered to this week, "Past due here" answered 3 (ASN-100245, -100247, -100248) and noted that
ASN-100241 is past due but outside the filter, in 13.8 seconds. "Show only shipments in transit for Delta
Electronics" set the chips to Expected arrival is this week; Status is In Transit; Partner is Delta Electronics,
3 rows (SQL: 3), in 6 seconds, the same at 390 × 844. "Create a shipment for PO-12345 from Acme Outdoor Co" was
**first refused** ("I can't create shipments…"): the sample's agent prompt and domain prompt both said the
assistant cannot create records. With both corrected (below) it opened the Add shipment form with PO number
and Partner filled and the card "Not saved yet. Review it and click Save."; after Cancel the count was still 40. On the page of
ASN-100241, "Is it late?" answered past due by 4 days, 170 of 230 units (74%), from the page's facts without a
query, in 7 seconds; "How much … received, line by line?" answered SKU-10061 110/110 and SKU-10075 60/120.

The correction (sample commit `cf6bb05`) had two halves. The agent prompt,
`src/app/(secure)/(cc)/command-center/[domainSlug]/[[...id]]/server/prompt.ts`, used to say "This agent is
read-only … explain that write actions are not available". The template ships the Safety section below, so an
app made from it needs no change there; core allows page actions by itself, but an explicit "read-only" in the
app's prompt still wins:

```text
- Only SELECT statements via **queryDatabase** — never INSERT, UPDATE, DELETE, or DROP.
- You never change data yourself: **queryDatabase** only reads. When the user asks to create or change a record, or to filter a list, and the page offers a page action for it (a tool named `page_…`, listed in the page context), run that action at once without asking first: it only fills the page's own form or search, and the user reviews and saves. When no page action fits, say which page does it.
```

The other half is the domain's base prompt (step 2).

The declaration. The sample wrapped core's hook once, so that every page drops its empty facts the same way:

```ts
// _shared/hooks/use-page-assistant.ts
import { type CommandCenterPageDeclaration, useCommandCenterPage } from '@wayvo-ai/core/hooks';

export function usePageAssistant(page: PageAssistantDeclaration, facts?: PageAssistantFacts): void {
  const declared: NonNullable<CommandCenterPageDeclaration['facts']> = {};
  for (const [key, value] of Object.entries(facts ?? {})) {
    if (value != null) declared[key] = value;
  }
  useCommandCenterPage({
    domain: page.domain,
    summary: page.summary,
    suggestions: [...page.suggestions],
    ...(Object.keys(declared).length > 0 ? { facts: declared } : {}),
  });
}
```

What a page declares is data beside the page (`lib/page-assistant.ts`), pure and tested:

```ts
export const SHIPMENT_LIST_ASSISTANT: PageAssistantDeclaration = {
  domain: INBOUND_DOMAIN_SLUG,
  summary: 'The Inbound shipments list: one row per shipment a partner is sending to a facility, with … ',
  suggestions: [
    { label: 'Past due here', text: 'Which of the shipments on this list are past due, and by how many days?' },
    { label: 'Biggest arrivals', text: 'Which shipments arriving this week carry the most units?' },
    { label: 'Show in transit', text: 'Show only the shipments that are in transit.' },
  ],
};

export function shipmentListFacts({ filters, activeCard, counts }): PageAssistantFacts {
  return {
    'Active filters': describeShipmentFilters(filters),          // "Expected arrival is this week; Status is In Transit"
    'Selected KPI card': activeCard ? KPI_LABEL[activeCard] : 'none',
    'KPI card counts': counts ? `${describeKpiCounts(counts)} (shipments matching the search)` : undefined,
  };
}
```

In the list's `page-content.tsx`, the hook and the prop:

```tsx
import { type PageLayoutAssistantOptions, PageLayoutTemplate } from '@wayvo-ai/core/ui/components';

const PAGE_ASSISTANT: PageLayoutAssistantOptions<InboundShipment> = {
  newRecord: { fields: [...NEW_SHIPMENT_FIELDS], hint: NEW_SHIPMENT_HINT },
  edit: false,
};
// … inside the component, read on every render:
usePageAssistant(SHIPMENT_LIST_ASSISTANT, shipmentListFacts({ filters, activeCard: active, counts }));
// …
<PageLayoutTemplate /* … */ pageAssistant={PAGE_ASSISTANT} />
```

On the detail page the hook sits before the early returns, with no record while it loads:

```tsx
usePageAssistant(shipmentDetailAssistant(row), shipmentDetailFacts(row));

if (status === 'loading') { /* … */ }
```

**Done when**: the launcher shows on each declared page and on no other page of the app, at 1440 × 900 and
390 × 844, for a user who holds `core.ccDomains.use`; the panel names the page and the number of facts, and
shows the page's own three chips; the request the panel posts (the browser's network tab, the chat request)
carries the domain's slug, the summary, the facts with their current values (change a filter and ask again: the
fact changes) and the list's actions; the facts' numbers equal SQL. Then three checks with the model, each
compared with SQL or with what the page then shows: a question about what is on the page (the sample: "Past due
here" → 3 on the this-week list); a sentence that filters (the sample: "Show only shipments in transit for Delta
Electronics" → three chips, 3 rows, SQL 3); a sentence that creates (the sample: "Create a shipment for PO-12345
from Acme Outdoor Co" → the Add form opens with those two fields filled, the card says it is not saved, and the
table's count is unchanged after Cancel). On the detail page, one question answered from the facts. `pnpm
typecheck` passes and the pages' existing tests pass.

**Commit**: "Page assistant on the `<things>` list and detail page".

**Gotchas**

- **If the assistant answers "I can't create …" instead of opening the form**, a prompt told it so. Read the
  Safety section of the app's `server/prompt.ts` (an app copied from an older template may still have "write
  actions are not available": replace the line with the template's) and the domain's base prompt (step 2; a
  follow-up migration when the seed is applied). Do not work around it in the page's hint.
- **Only `useCommandCenterPage` shows the launcher** (from `@wayvo-ai/core/hooks`; also `usePageAction` and
  `useStoreFormAction`). `PageLayoutTemplate` registers its filter, add and edit actions on every table page,
  but those do not switch the launcher on, and neither does the `pageAssistant` prop: it only shapes them.
  `useCommandCenterPage({})` is enough to enable it.
- **Cuts.** Core cuts a fact's name at 60 characters and its value at 500, a summary at 2,000 and the title at
  200, and keeps at most 40 facts and 12 actions. Nothing fails; in development the browser console says what
  was cut (`[page assistant] …`). Keep the name short and explain in the value.
- **The hook goes before a page's early returns** (it is a hook), called once per page-content component, with
  the facts of the current render. A fact that is not known yet is left out, never sent as zero.
- **The `pageAssistant` prop's type is `PageLayoutAssistantOptions<Row>`**, from `@wayvo-ai/core/ui/components`.
  Its keys: `newRecord` (`fields`, `hint`), `edit` (`false`, or `fields`, `hint`, `findBy`) and `filter`
  (`false` to leave it off).
- **`edit: false` when a row opens as a read-only peek** (phase 1, step 10): only the user's Edit button turns
  the sheet into the form.
- **The filter action goes through natural-language search**, so it needs the `fast` model as well as the chat's,
  shows in `wv_ai_invocations` as `smart_search_nl_parse`, and refines the chips already on the list (the
  sample's "this week" chip stayed).
- **Keep SQL-looking phrases out of summaries.** The firewall in front of the deployed apps (QA included) refuses
  a request body that holds a semicolon followed by "open <word>" or "declare <word>", and the summary is posted
  with every question. Join clauses with commas or full stops, and test the summaries for it.
- **The panel stays open across navigation**, also onto a page that did not declare itself; once closed there,
  the launcher is gone until a declaring page.
- The launcher needs `core.ccDomains.use` and the Command Center feature on, and never shows on Command Center's
  own pages. The agent itself requires the app's `pageAssistant.use` (granted since the template's assistant
  grants migration).
- A page's suggestions replace the domain's in the panel; without any, the domain's show.
- Core's `/hooks` also exports a `usePageAssistant`: a handle that opens the panel from a page's own button, and
  does not enable the assistant. The sample's wrapper has the same name: import it from `_shared`, or name yours
  differently.

---

## Step 4. Tests, checks and docs

**Goal**: the tests the testing rules call for on phase 3's work, a clean run of every check including a build,
and docs that say what the assistant knows and what a developer needs locally.

**Ask for**: nothing new. Confirm the sentences that describe the domain and the pages that have the assistant.

**Prompt**

```text
Finish phase 3: add the tests the testing rules call for on what we built (the domain migration's shape, the page-assistant declarations), run the full checks (typecheck, lint, tests, build) and fix what they find, and update AGENTS.md and README.md: Command Center has <a/an Name> domain, the <things> pages have the page assistant, and what a developer needs locally (wayvo-rs, the model key).
```

**Sample**

```text
Finish phase 3: add the tests the testing rules call for on what we built (the domain migration's shape, the page-assistant declarations), run the full checks (typecheck, lint, tests, build) and fix what they find, and update AGENTS.md and README.md: Command Center has an Inbound domain, the shipments pages have the page assistant, and what a developer needs locally (wayvo-rs, the model key).
```

Result: `src/test/cc-inbound-domain.test.ts` (16 tests) and `inbound/shipments/lib/page-assistant.test.ts`;
`AGENTS.md`, `README.md` and `.cursor/rules/project.mdc`. At the tag `phase-3`, where the sample still had its
own embedding script and a test of that script's pure parts (its prompt named them too), the run was 48 test
files, 280 tests passed, 1 skipped, and the build passed.

**Tests**

- **The migration's shape**, read as text (no database): the first line is the feature header; no
  `CREATE SCHEMA`, no `CREATE EXTENSION` and no schema name anywhere; it writes only the four `cc_*` tables; the
  ids equal the ids module; every upsert is guarded by `updated_by = 'system'`; the domain's roles, routes and
  icon; the base prompt names each table, every status and each derived term; the greeting and the suggestions
  as `{ label, text }`; the schema describes the tables under bare names, only columns the tables have, each with
  a description, the status values equal to the DataSource's; the relationship; the rules approved, each with a
  test question and SQL; the derived terms stated as the app's pages state them; each example one `SELECT` over
  the domain's tables; rules and examples inserted as `system`, approved, without embeddings; and neither the
  domain's base prompt nor the agent prompt (`server/prompt.ts`) says the assistant cannot create records: both
  mention the page action.
- **The declarations**: every summary within 2,000 characters and free of the firewall's phrases; every fact
  name within 60 characters; the filters in words for each operator the list uses, "none" when empty; unknown
  facts left out; the detail page's declaration with and without a record; the new-record fields all attributes
  of the row type.

**What the docs must now say**: Command Center has the domain (its slug, who may use it, its routes, what it
seeds, where the ids are, that it names no schema, how to change the seed, `pnpm wayvo cc:embed` after a first
migrate or a changed rule, in every environment, with `--check` in the deploy checklist); which pages have the
page assistant, what each declares and what the assistant can do there, and that it never saves; what a
developer needs locally (Rust, wayvo-rs through `pnpm dev`, the token, the pin, a model key with credits or the
managed configuration) and how to diagnose a failing call (point to `command-center-pattern.mdc` rather than
repeat it). Replace the "Command Center ships as the shell only" line in
`project.mdc`.

**Done when**: `pnpm typecheck && pnpm format && pnpm lint:all && pnpm test --run` passes, and you state the
numbers; `pnpm build` passes; `pnpm check:unused` reports nothing the phase added; `pnpm wayvo cc:embed --check`
exits 0 (it only reads, and needs the tunnel); the docs say the above and hold no key and no token (search the
diff for `KEY=` and `TOKEN=` followed by a value); the docs say which model
configuration is in force and claim no model answer nobody saw; `git status` is clean after the commit. Tag the result if the developer wants (`phase-3` in
the sample).

**Commit**: "Tests, checks and docs for phase 3".

**Gotchas**

- No test may need the tunnel, a database, wayvo-rs or a model: the suite runs in CI. Test the migration as
  text. The embeddings are core's command: the app has nothing of its own to test there.
- A later migration that changes the seed is a new file: point the test (and the ids module's file name) at it.
- `pnpm build` rewrites `src/lib/app-info.js`: do not commit that change (`git checkout src/lib/app-info.js`).
- Do not write an observed-looking answer into the README ("ask X and it says 4"). Give the question, and let
  the reader compare with the page.
- When phase 3 is done, the walkthrough is done. Tell the developer what is still theirs: deployment files
  (`project.mdc`, step 5), and in a deployment the model key or the managed configuration, and wayvo-rs through
  `WAYVO_RS_EMBEDDED=1` in the Helm values (`wayvo-rs/VENDORED.md`).
