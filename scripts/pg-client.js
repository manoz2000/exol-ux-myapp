/* Copyright (c) 2024-present Wayvo Corp. */

// One connected `pg` client on the app database, for the command-line scripts (scripts/migrate.ts, scripts/wayvo.ts).
// Loads .env and .env.local, then builds DATABASE_URL from the DB_* parts (scripts/database-url.mjs).

import dotenv from 'dotenv';
import { readFileSync } from 'node:fs';
import path from 'node:path';
import pg from 'pg';
import { ensureDatabaseUrl } from './database-url.mjs';

export async function getPgClient() {
  dotenv.config();
  dotenv.config({ path: path.resolve(process.cwd(), '.env.local') });
  const databaseUrl = ensureDatabaseUrl();
  if (!databaseUrl) {
    throw new Error('Set DB_HOST, DB_NAME and DB_USER (or DATABASE_URL).');
  }

  const { PG_SSL_CA, PG_SSL_CERT, PG_SSL_KEY } = process.env;
  let ssl;
  if (PG_SSL_CA && PG_SSL_CERT && PG_SSL_KEY) {
    ssl = {
      rejectUnauthorized: false,
      ca: readFileSync(PG_SSL_CA).toString(),
      cert: readFileSync(PG_SSL_CERT).toString(),
      key: readFileSync(PG_SSL_KEY).toString(),
    };
  }

  const client = new pg.Client({ connectionString: databaseUrl, ssl });
  try {
    await client.connect();
    return client;
  } catch (error) {
    console.error('Failed to connect to the database:', error);
    throw error;
  }
}
