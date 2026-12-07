#!/usr/bin/env node
/**
 * scripts/migrate.ts (run with tsx)
 *
 * Usage:
 *   pnpm exec tsx scripts/migrate add <migration_name>   create migrations/<UTC date>_<name>.sql (header only)
 *   pnpm migrate                                         apply every pending migration (tsx scripts/migrate run)
 *
 * `run` reads the database from .env / .env.local (scripts/pg-client.js) and makes the same check as boot first: no
 * placeholder app id, and the first schema DB_SEARCH_PATH names exists. On a shared database, ask before running it.
 */

import fs from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { runMigrationsLocked } from '@wayvo-ai/core/cli';
import { APP_ID } from '../src/lib/common/app-id';
import { assertMigrationTarget } from '../src/lib/server/init/migration-target';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

async function addMigration(rawName) {
  if (!rawName) {
    console.error('Usage: migrate.js add <migration_name>');
    process.exit(1);
  }

  const name = rawName
    .toLowerCase()
    .trim()
    .replace(/\s+/g, '_')
    .replace(/[^a-z0-9_]/g, '');

  const date = new Date().toISOString().slice(0, 10).replace(/-/g, '');
  const fileName = `${date}_${name}.sql`;

  const migrationsDir = path.resolve(process.cwd(), 'migrations');
  const filePath = path.join(migrationsDir, fileName);

  await fs.mkdir(migrationsDir, { recursive: true });

  const template = `-- Migration: ${fileName}

-- Write your SQL statements below. The framework will wrap this file in a transaction.
`;

  await fs.writeFile(filePath, template, { flag: 'wx' });
  console.info(`✔ Created migration: ${path.relative(process.cwd(), filePath)}`);
}

async function executeMigrations() {
  try {
    const pgClientJsPath = path.resolve(__dirname, './pg-client.js');
    const { getPgClient } = await import(pathToFileURL(pgClientJsPath).href);
    const client = await getPgClient();

    // The same check the app makes at boot: no placeholder app id, and the schema the search path names first exists.
    await assertMigrationTarget(APP_ID, client);

    await runMigrationsLocked(client, console as any);
    console.info('✔ Migrations run successfully');
  } catch (err) {
    console.error('✖ Migration run failed:', err);
    process.exit(1);
  }
}

async function main() {
  const [, , command, arg] = process.argv;

  switch (command) {
    case 'add':
      await addMigration(arg);
      break;

    case 'run':
      await executeMigrations();
      break;

    default:
      console.error(`Unknown command: ${command}`);
      console.error('Usage: migrate.js <add|run> [migration_name]');
      process.exit(1);
  }
}

main()
  .catch((err) => {
    console.error('✖ Error:', err);
  })
  .finally(() => {
    process.exit(0);
  });
