/* Copyright (c) 2024-present Wayvo Corp. */

import { describe, expect, it } from 'vitest';
import { buildDatabaseUrl, ensureDatabaseUrl } from '../../scripts/database-url.mjs';

const PARTS = { DB_HOST: 'db.internal', DB_NAME: 'app', DB_USER: 'ux-app-user' };

describe('the app database URL from its parts', () => {
  it('is not built when DB_HOST is unset, so DATABASE_URL is used as given', () => {
    expect(buildDatabaseUrl({ DB_NAME: 'app', DB_USER: 'u' })).toBeUndefined();
    const env = { DATABASE_URL: 'postgresql://given/app' };
    expect(ensureDatabaseUrl(env)).toBe('postgresql://given/app');
  });

  it('defaults the port and leaves the password and options out when unset', () => {
    expect(buildDatabaseUrl(PARTS)).toBe('postgresql://ux-app-user@db.internal:5432/app');
  });

  it('escapes the user and password, and sends the SSL mode and search path', () => {
    const url = buildDatabaseUrl({
      ...PARTS,
      DB_PORT: '15432',
      DB_PASSWORD: 'p@ss/w:rd #1',
      DB_SSLMODE: 'no-verify',
      DB_SEARCH_PATH: 'visibility, public',
    });
    expect(url).toBe(
      'postgresql://ux-app-user:p%40ss%2Fw%3Ard%20%231@db.internal:15432/app?sslmode=no-verify&options=-c%20search_path%3Dvisibility%2Cpublic',
    );
    const parsed = new URL(url as string);
    expect(decodeURIComponent(parsed.password)).toBe('p@ss/w:rd #1');
    expect(parsed.searchParams.get('options')).toBe('-c search_path=visibility,public');
  });

  it('wins over a DATABASE_URL that is also set', () => {
    const env: Record<string, string | undefined> = { ...PARTS, DATABASE_URL: 'postgresql://old/db' };
    expect(ensureDatabaseUrl(env)).toBe('postgresql://ux-app-user@db.internal:5432/app');
    expect(env.DATABASE_URL).toBe('postgresql://ux-app-user@db.internal:5432/app');
  });

  it('refuses half a configuration and values it cannot send safely', () => {
    expect(() => buildDatabaseUrl({ DB_HOST: 'h' })).toThrow('DB_NAME and DB_USER must be set');
    expect(() => buildDatabaseUrl({ ...PARTS, DB_PORT: 'abc' })).toThrow('DB_PORT');
    expect(() => buildDatabaseUrl({ ...PARTS, DB_SSLMODE: 'maybe' })).toThrow('DB_SSLMODE');
    expect(() => buildDatabaseUrl({ ...PARTS, DB_SEARCH_PATH: 'a; drop' })).toThrow('DB_SEARCH_PATH');
  });
});
