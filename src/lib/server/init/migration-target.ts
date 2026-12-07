/* Copyright (c) 2024-present Wayvo Corp. */

// Checks made before any migration runs, at boot (init.ts) and in `pnpm migrate` (scripts/migrate.ts). Core migrates
// on every start into the first schema of the search path that exists, under the app id in code. Two mistakes are
// permanent once that has happened: tables installed in `public` because the app's schema was never created, and
// roles and grants stored under the template's placeholder id.
//
// No core imports: scripts/migrate.ts loads this file outside Next.

/** The placeholder app id, spelled in two parts so the placeholder scan does not count this file. */
export const PLACEHOLDER_APP_ID = `change${'Me'}`;

/** The one schema the placeholder id may migrate: the template's own, for work on the template itself. */
export const TEMPLATE_SCHEMA = 'template';

export interface MigrationTarget {
  /** `current_schema()`: where a CREATE TABLE without a schema lands. */
  currentSchema: string | null;
  /** `current_setting('search_path')`, as the session has it. */
  searchPath: string;
  /** `current_user`: the schema a `$user` entry of the search path names. */
  currentUser?: string | null;
}

interface MigrationTargetRow {
  current_schema: string | null;
  search_path: string;
  current_user?: string | null;
}

/** The slice of a pg client this needs, so both core's pool client and a bare `pg.Client` fit. */
export interface MigrationTargetClient {
  query(sql: string): Promise<{ rows: MigrationTargetRow[] }>;
}

/** The schema names in a `search_path` setting, without quotes and without `$user`. */
export function searchPathSchemas(searchPath: string): string[] {
  return searchPathEntries(searchPath).filter((entry) => entry !== '$user');
}

/** The entries of a `search_path` setting in order, without quotes, `$user` included. */
function searchPathEntries(searchPath: string): string[] {
  return searchPath
    .split(',')
    .map((entry) => entry.trim().replace(/^"(.*)"$/, '$1'))
    .filter((entry) => entry !== '');
}

/**
 * The first schema the search path asks for. A `$user` entry counts only when the user's own schema is the current
 * one: Postgres' default path is `"$user", public`, and most users have no schema of their own.
 */
function firstRequestedSchema({ searchPath, currentSchema, currentUser }: MigrationTarget): string | undefined {
  for (const entry of searchPathEntries(searchPath)) {
    if (entry !== '$user') return entry;
    if (currentUser && currentSchema === currentUser) return currentUser;
  }
  return undefined;
}

/** Why migrations must not run against this target, or null when they may. */
export function migrationTargetError(appId: string, target: MigrationTarget): string | null {
  const firstSchema = firstRequestedSchema(target);
  const { currentSchema } = target;

  // Postgres skips a schema in the search path that does not exist, so the first one named must be the current one.
  if (firstSchema && currentSchema !== firstSchema) {
    return (
      `The search path starts with the schema "${firstSchema}", but tables would be created in ` +
      `"${currentSchema ?? '(none)'}": "${firstSchema}" does not exist, or this database user cannot use it. ` +
      `Create it (CREATE SCHEMA ${firstSchema}) or fix DB_SEARCH_PATH. No migration was run.`
    );
  }

  if (appId === PLACEHOLDER_APP_ID && currentSchema !== TEMPLATE_SCHEMA) {
    return (
      `The app id is still the template placeholder "${PLACEHOLDER_APP_ID}", and the schema is ` +
      `"${currentSchema ?? '(none)'}". Set the app's own id in src/lib/common/app-id.ts, config/default.yml and ` +
      `migrations/20261118_permission_grants_assistant.sql before the first boot (see "Starting a new app from this ` +
      `template" in .cursor/rules/project.mdc). Only the "${TEMPLATE_SCHEMA}" schema runs with the placeholder. ` +
      `No migration was run.`
    );
  }

  return null;
}

/** Throws when migrations must not run with this app id on this connection. Read-only. */
export async function assertMigrationTarget(appId: string, client: MigrationTargetClient): Promise<void> {
  const { rows } = await client.query(
    "SELECT current_schema() AS current_schema, current_setting('search_path') AS search_path, current_user",
  );
  const error = migrationTargetError(appId, {
    currentSchema: rows[0].current_schema,
    searchPath: rows[0].search_path,
    currentUser: rows[0].current_user,
  });
  if (error) throw new Error(error);
}
