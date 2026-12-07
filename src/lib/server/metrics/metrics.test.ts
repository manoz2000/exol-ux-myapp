/* Copyright (c) 2024-present Wayvo Corp. */

import { deriveMetricRender, METRIC_COLUMN_TYPES, validateMetricRender } from '@wayvo-ai/core/common';
import { describe, expect, it, vi } from 'vitest';
import { metrics } from './index';

// A metric's guard may import `authorize` from core's server barrel, which does not load under Vitest.
vi.mock('@wayvo-ai/core/server', () => ({ authorize: () => true }));

/**
 * Mirrors core's boot-time `validateMetricDefinitions` (not exported from the public barrels) so a
 * broken definition fails here instead of at `pnpm dev` / deploy. Placeholder detection uses the
 * same rule as core's SQL binder: `:name` counts only when not preceded by `:` (casts) or a word
 * character.
 */
const ID_RE = /^[a-z][a-z0-9_]*$/;
const PLACEHOLDER_RE = /(?<![:\w]):([A-Za-z_][A-Za-z0-9_]*)/g;

function placeholdersOf(sql: string): string[] {
  return [...new Set([...sql.matchAll(PLACEHOLDER_RE)].map((m) => m[1]))];
}

describe('metrics registry', () => {
  it('has unique, well-formed ids', () => {
    const ids = metrics.map((m) => m.id);
    expect(new Set(ids).size).toBe(ids.length);
    for (const id of ids) {
      expect(id).toMatch(ID_RE);
      expect(id.length).toBeLessThanOrEqual(128);
    }
  });

  describe.each(metrics.map((m) => [m.id, m] as const))('%s', (_id, def) => {
    it('has a name, description and a requirement', () => {
      expect(def.name.trim()).not.toBe('');
      expect(def.name.length).toBeLessThanOrEqual(256);
      expect(def.description.trim()).not.toBe('');
      expect(def.requires).toBeDefined();
    });

    it('declares unique columns with known types', () => {
      expect(def.columns.length).toBeGreaterThan(0);
      const names = def.columns.map((c) => c.name);
      expect(new Set(names).size).toBe(names.length);
      for (const col of def.columns) {
        expect(METRIC_COLUMN_TYPES).toContain(col.type);
      }
    });

    // Function-form metrics bind their own positional parameters.
    it.skipIf(typeof def.query.fn === 'function')(
      'binds every SQL placeholder to a declared param and uses every param',
      () => {
        expect(typeof def.query.sql).toBe('string');
        const placeholders = placeholdersOf(def.query.sql as string);
        const paramKeys = Object.keys(def.params.shape);
        expect(placeholders.filter((p) => !paramKeys.includes(p))).toEqual([]);
        expect(paramKeys.filter((k) => !placeholders.includes(k))).toEqual([]);
      },
    );

    it('has a render that matches its columns', () => {
      expect(validateMetricRender(def.render, def.columns)).toBeNull();
    });

    it('lists only derivable alternate views', () => {
      for (const view of def.views ?? []) {
        expect(view).not.toBe('default');
        expect(deriveMetricRender(view, def.render, def.columns).error).toBeUndefined();
      }
    });

    it('is offered to Command Center with a valid domains value', () => {
      const cc = def.commandCenter;
      expect(cc).toBeDefined();
      const domains = cc?.domains;
      expect(domains === '*' || (Array.isArray(domains) && domains.length > 0)).toBe(true);
    });
  });
});
