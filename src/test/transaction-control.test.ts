/* Copyright (c) 2024-present Wayvo Corp. */

import { globSync, readFileSync } from 'node:fs';
import { expect, it } from 'vitest';

// Core's audit emitter recognizes a transaction by the mark `beginTransaction` sets, so every transaction the
// app opens must go through core's helpers (`beginTransaction` / `commitTransaction` / `rollbackTransaction`).
const RAW = /\.query\(\s*['"`]\s*(BEGIN|COMMIT|ROLLBACK|START TRANSACTION)\b/i;

it('no raw transaction control outside the core helpers', () => {
  const offenders = globSync('src/**/*.{ts,tsx}', { exclude: (f) => f.includes('__tests__') }).filter((f) =>
    RAW.test(readFileSync(f, 'utf8')),
  );
  expect(offenders).toEqual([]);
});
