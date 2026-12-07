/* Copyright (c) 2024-present Wayvo Corp. */

import fs from 'node:fs';
import { describe, expect, it } from 'vitest';
import { parse } from 'yaml';
import { APP_ID } from '@/lib/common/app-id';

const GRANTS_MIGRATION = 'migrations/20261118_permission_grants_assistant.sql';

// The app id lives in three places that cannot import each other: code, config and SQL.
describe('app id', () => {
  it('is a valid permission area', () => {
    expect(APP_ID).toMatch(/^[a-z][a-zA-Z0-9]*$/);
    expect(['core', 'legacy']).not.toContain(APP_ID);
  });

  it('matches appId in config/default.yml', () => {
    expect(parse(fs.readFileSync('config/default.yml', 'utf8')).appId).toBe(APP_ID);
  });

  it('is the only app id the assistant grants migration names', () => {
    const sql = fs.readFileSync(GRANTS_MIGRATION, 'utf8').replace(/^--.*$/gm, '');
    const ids = [...sql.matchAll(/'([A-Za-z0-9]+)(?:\.[A-Za-z]+\.[a-z-]+)?'/g)].map((match) => match[1]);
    const allowed = new Set([APP_ID, 'core', 'migration', 'admin']);
    expect(ids.filter((id) => !allowed.has(id) && id !== 'app_admin')).toEqual([]);
    expect(ids).toContain(APP_ID);
  });
});
