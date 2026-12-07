/* Copyright (c) 2024-present Wayvo Corp. */
import fs from 'node:fs';
import path from 'node:path';
import { describe, expect, it } from 'vitest';
import ts from '@typescript/typescript6';

function walk(dir: string, out: string[] = []): string[] {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      if (entry.name !== 'node_modules' && entry.name !== '__tests__') walk(full, out);
    } else if (/\.tsx?$/.test(entry.name)) out.push(full);
  }
  return out;
}

/**
 * Source with comments removed and string/template literals emptied.
 *
 * A bare `text.includes('defineAction(')` is not enough: the App generator
 * (`src/app/(secure)/gen/generate.ts`) is a `'use server'` module that WRITES a `defineAction(…)`
 * line into an app's action list as a template string. That is emitted text, not a call, and it
 * must not be reported. Quoted with `'` or `"` never spans a line, so a `/regex/` that happens to
 * contain one desyncs at most to the end of that line.
 */
function stripCommentsAndStrings(source: string): string {
  let out = '';
  let i = 0;
  while (i < source.length) {
    const two = source.slice(i, i + 2);
    if (two === '//') {
      const end = source.indexOf('\n', i);
      i = end === -1 ? source.length : end;
      continue;
    }
    if (two === '/*') {
      const end = source.indexOf('*/', i + 2);
      i = end === -1 ? source.length : end + 2;
      continue;
    }
    const ch = source[i];
    if (ch === "'" || ch === '"' || ch === '`') {
      let j = i + 1;
      while (j < source.length && source[j] !== ch) {
        if (source[j] === '\\') j += 1;
        else if (source[j] === '\n' && ch !== '`') break;
        j += 1;
      }
      out += `${ch}${ch}`;
      i = source[j] === ch ? j + 1 : j;
      continue;
    }
    out += ch;
    i += 1;
  }
  return out;
}

describe('registry handler boundaries', () => {
  it('keeps locally imported implementations out of the Next Server Action manifest', () => {
    // Registry handlers run through /api/action. A file-level directive registers
    // their exports as Next Server Actions on every page importing app initialization.
    const implementations = new Set<string>();
    for (const file of walk(path.resolve('src/lib/server/actions'))) {
      const source = ts.createSourceFile(file, fs.readFileSync(file, 'utf8'), ts.ScriptTarget.Latest, true);
      for (const statement of source.statements) {
        if (!ts.isImportDeclaration(statement) || !ts.isStringLiteral(statement.moduleSpecifier)) continue;
        const clause = statement.importClause;
        if (clause?.isTypeOnly) continue;
        if (
          clause &&
          !clause.name &&
          clause.namedBindings &&
          ts.isNamedImports(clause.namedBindings) &&
          clause.namedBindings.elements.length > 0 &&
          clause.namedBindings.elements.every((element) => element.isTypeOnly)
        )
          continue;
        const specifier = statement.moduleSpecifier.text;
        const base = specifier.startsWith('@/')
          ? path.resolve('src', specifier.slice(2))
          : specifier.startsWith('.')
            ? path.resolve(path.dirname(file), specifier)
            : undefined;
        if (!base) continue;
        const resolved = [base, `${base}.ts`, `${base}.tsx`, path.join(base, 'index.ts')].find(
          (candidate) => fs.existsSync(candidate) && fs.statSync(candidate).isFile(),
        );
        expect(resolved, `Cannot resolve ${specifier} imported by ${file}`).toBeDefined();
        if (resolved) implementations.add(resolved);
      }
    }
    const offenders = [...implementations].filter((file) => {
      const source = ts.createSourceFile(file, fs.readFileSync(file, 'utf8'), ts.ScriptTarget.Latest, true);
      for (const statement of source.statements) {
        if (!ts.isExpressionStatement(statement) || !ts.isStringLiteral(statement.expression)) break;
        if (statement.expression.text === 'use server') return true;
      }
      return false;
    });
    expect(offenders.map((file) => path.relative(process.cwd(), file))).toEqual([]);
  });
});

describe('defineAction placement (spec §4.4)', () => {
  it("never appears in a 'use server' module", () => {
    const offenders = walk(path.resolve('src')).filter((file) => {
      const text = fs.readFileSync(file, 'utf8');
      if (!/^\s*(\/\*[\s\S]*?\*\/\s*)?['"]use server['"]/.test(text)) return false;
      return /(^|[^A-Za-z0-9_$.])defineAction\s*\(/.test(stripCommentsAndStrings(text));
    });
    expect(offenders).toEqual([]);
  });

  it('sees through a string literal but not past a real call', () => {
    const emitted = "'use server';\nconst line = `  defineAction({ name: 'x' }),`;\n";
    const real = "'use server';\nimport { defineAction } from 'x';\nexport const A = [defineAction({})];\n";
    expect(/(^|[^A-Za-z0-9_$.])defineAction\s*\(/.test(stripCommentsAndStrings(emitted))).toBe(false);
    expect(/(^|[^A-Za-z0-9_$.])defineAction\s*\(/.test(stripCommentsAndStrings(real))).toBe(true);
  });
});
