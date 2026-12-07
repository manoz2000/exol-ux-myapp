/* Copyright (c) 2024-present Wayvo Corp. */

// The app database's connection, from separate properties. Core takes the primary as one URL (DATABASE_URL), and so do
// wayvo-rs and the scripts here, so every entry point calls ensureDatabaseUrl() once its .env files are loaded:
// scripts/dev.mjs, next.config.ts, scripts/docker-entrypoint.sh (through the CLI form below) and each script that
// opens its own connection. A new entry point that reads DATABASE_URL must call it too.
//
//   DB_HOST         required to use the parts; when it is set the parts win over any DATABASE_URL
//   DB_PORT         default 5432
//   DB_NAME         required
//   DB_USER         required
//   DB_PASSWORD     optional
//   DB_SSLMODE      optional: disable | no-verify | require | verify-full
//   DB_SEARCH_PATH  optional, e.g. "visibility": sent as the session's search_path
//
// With DB_HOST unset, DATABASE_URL is used as given.

const SSL_MODES = ['disable', 'no-verify', 'require', 'verify-full'];
const SEARCH_PATH_PATTERN = /^[a-z_][a-z0-9_]*(\s*,\s*[a-z_][a-z0-9_]*)*$/;

/**
 * The URL the DB_* variables describe, or undefined when DB_HOST is not set.
 * @param {Record<string, string | undefined>} env
 * @returns {string | undefined}
 */
export function buildDatabaseUrl(env) {
  const host = env.DB_HOST?.trim();
  if (!host) return undefined;

  const missing = ['DB_NAME', 'DB_USER'].filter((name) => !env[name]?.trim());
  if (missing.length) throw new Error(`DB_HOST is set, so ${missing.join(' and ')} must be set too`);

  const port = env.DB_PORT?.trim() || '5432';
  if (!/^\d+$/.test(port) || Number(port) < 1 || Number(port) > 65535) {
    throw new Error('DB_PORT must be a port number');
  }

  const params = new URLSearchParams();
  const sslMode = env.DB_SSLMODE?.trim();
  if (sslMode) {
    if (!SSL_MODES.includes(sslMode)) throw new Error(`DB_SSLMODE must be one of: ${SSL_MODES.join(', ')}`);
    params.set('sslmode', sslMode);
  }
  const searchPath = env.DB_SEARCH_PATH?.trim();
  if (searchPath) {
    if (!SEARCH_PATH_PATTERN.test(searchPath)) throw new Error('DB_SEARCH_PATH must be a comma list of schema names');
    params.set('options', `-c search_path=${searchPath.replace(/\s+/g, '')}`);
  }

  const user = encodeURIComponent(env.DB_USER.trim());
  const password = env.DB_PASSWORD ? `:${encodeURIComponent(env.DB_PASSWORD)}` : '';
  // URLSearchParams writes a space as "+", which libpq-style parsers read literally: use %20.
  const query = params.size ? `?${params.toString().replace(/\+/g, '%20')}` : '';
  return `postgresql://${user}${password}@${host}:${port}/${encodeURIComponent(env.DB_NAME.trim())}${query}`;
}

/**
 * Sets DATABASE_URL from the DB_* variables when DB_HOST is set, and returns the URL in effect (undefined when
 * neither is set).
 * @param {Record<string, string | undefined>} [env]
 * @returns {string | undefined}
 */
export function ensureDatabaseUrl(env = process.env) {
  const url = buildDatabaseUrl(env);
  if (url) env.DATABASE_URL = url;
  return env.DATABASE_URL || undefined;
}

// CLI form, for the container entrypoint: prints the URL in effect (nothing when none is configured).
if (process.argv[1] && import.meta.url === new URL(`file://${process.argv[1]}`).href) {
  try {
    process.stdout.write(ensureDatabaseUrl() ?? '');
  } catch (error) {
    console.error(`database-url: ${error.message}`);
    process.exit(1);
  }
}
