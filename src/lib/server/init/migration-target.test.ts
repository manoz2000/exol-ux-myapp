/* Copyright (c) 2024-present Wayvo Corp. */

import { describe, expect, it } from 'vitest';
import {
  assertMigrationTarget,
  migrationTargetError,
  PLACEHOLDER_APP_ID,
  searchPathSchemas,
  TEMPLATE_SCHEMA,
} from './migration-target';

describe('searchPathSchemas', () => {
  it('reads a DB_SEARCH_PATH list', () => {
    expect(searchPathSchemas('appointments,public')).toEqual(['appointments', 'public']);
  });

  it('drops $user and quotes from the Postgres default', () => {
    expect(searchPathSchemas('"$user", public')).toEqual(['public']);
  });
});

describe('migrationTargetError', () => {
  it('allows an app with its own id in its own schema', () => {
    expect(
      migrationTargetError('appt', { currentSchema: 'appointments', searchPath: 'appointments,public' }),
    ).toBeNull();
  });

  it('allows the Postgres default search path', () => {
    expect(migrationTargetError('appt', { currentSchema: 'public', searchPath: '"$user", public' })).toBeNull();
  });

  it('allows the Postgres default search path when the user has a schema of their own', () => {
    expect(
      migrationTargetError('appt', {
        currentSchema: 'app_user',
        searchPath: '"$user", public',
        currentUser: 'app_user',
      }),
    ).toBeNull();
  });

  it('refuses a named schema that is missing even when the user schema comes after it', () => {
    expect(
      migrationTargetError('appt', {
        currentSchema: 'app_user',
        searchPath: 'appointments,"$user"',
        currentUser: 'app_user',
      }),
    ).toContain('"appointments" does not exist');
  });

  it('refuses when the first schema of the search path does not exist, so tables would land in public', () => {
    const error = migrationTargetError('appt', { currentSchema: 'public', searchPath: 'appointments,public' });
    expect(error).toContain('"appointments" does not exist');
    expect(error).toContain('CREATE SCHEMA appointments');
  });

  it('refuses when no schema of the search path exists', () => {
    expect(migrationTargetError('appt', { currentSchema: null, searchPath: 'appointments' })).toContain('"(none)"');
  });

  it('refuses the placeholder app id outside the template schema', () => {
    const error = migrationTargetError(PLACEHOLDER_APP_ID, { currentSchema: 'hub', searchPath: 'hub,public' });
    expect(error).toContain('template placeholder');
    expect(error).toContain('src/lib/common/app-id.ts');
  });

  it('refuses the placeholder app id in public', () => {
    expect(
      migrationTargetError(PLACEHOLDER_APP_ID, { currentSchema: 'public', searchPath: '"$user", public' }),
    ).toContain('template placeholder');
  });

  it('allows the placeholder app id in the template schema', () => {
    expect(
      migrationTargetError(PLACEHOLDER_APP_ID, {
        currentSchema: TEMPLATE_SCHEMA,
        searchPath: `${TEMPLATE_SCHEMA},public`,
      }),
    ).toBeNull();
  });

  it('reports the missing schema first when the placeholder id is also in use', () => {
    const error = migrationTargetError(PLACEHOLDER_APP_ID, {
      currentSchema: 'public',
      searchPath: `${PLACEHOLDER_APP_ID.toLowerCase()},public`,
    });
    expect(error).toContain('does not exist');
  });
});

describe('assertMigrationTarget', () => {
  const clientFor = (current_schema: string | null, search_path: string) => ({
    query: async () => ({ rows: [{ current_schema, search_path }] }),
  });

  it('resolves for a valid target', async () => {
    await expect(
      assertMigrationTarget('appt', clientFor('appointments', 'appointments,public')),
    ).resolves.toBeUndefined();
  });

  it('throws for the placeholder id in an app schema', async () => {
    await expect(assertMigrationTarget(PLACEHOLDER_APP_ID, clientFor('hub', 'hub,public'))).rejects.toThrow(
      'No migration was run',
    );
  });
});
