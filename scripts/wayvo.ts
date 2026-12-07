/* Copyright (c) 2024-present Wayvo Corp. */

// Core's `wayvo` CLI for this app: `pnpm wayvo <command>`. The one every app uses is `pnpm wayvo grants:new`
// (add `--write`), which writes the grants migration for the `defaultRoles` in src/lib/common/permissions.ts. Others:
// `pnpm wayvo prepare-db`, `pnpm wayvo create-operator <user> --email <email>`,
// `pnpm wayvo cc:embed` (embeddings for Command Center rules and examples a migration seeded; `--check` only counts).
//
// Core's CLI reads one DATABASE_URL; this app's database comes from the DB_* parts (scripts/database-url.mjs), so it
// is built here first. Before a command that migrates or writes, the same check `pnpm migrate` makes: no placeholder
// app id, and the schema the search path names first exists (otherwise the tables would land in `public`). Run it as
// the owner login: prepare-db installs every migration; create-operator reads the password from stdin.

import { runWayvoCli } from '@wayvo-ai/core/cli';
import { APP_ID } from '../src/lib/common/app-id';
import { assertMigrationTarget } from '../src/lib/server/init/migration-target';
import { getPgClient } from './pg-client.js';

/** Commands that change the database, so they run only against a checked target. */
const WRITES = new Set(['prepare-db', 'create-operator', 'grant-admin', 'cc:embed']);

async function main() {
  const args = process.argv.slice(2);
  // getPgClient loads .env / .env.local and sets DATABASE_URL from the DB_* parts.
  if (WRITES.has(args[0] ?? '')) {
    const client = await getPgClient();
    try {
      await assertMigrationTarget(APP_ID, client);
    } finally {
      await client.end();
    }
  }
  process.exit(await runWayvoCli(args));
}

main().catch((error: unknown) => {
  console.error('✖', error instanceof Error ? error.message : error);
  process.exit(1);
});
