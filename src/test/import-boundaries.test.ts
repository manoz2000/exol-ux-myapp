/* Copyright (c) 2024-present Wayvo Corp. */
import fs from 'node:fs';
import path from 'node:path';
import ts from '@typescript/typescript6';
import { describe, expect, it } from 'vitest';

function walk(dir: string): string[] {
  return fs.readdirSync(dir, { withFileTypes: true }).flatMap((entry) => {
    const file = path.join(dir, entry.name);
    return entry.isDirectory() ? walk(file) : /\.[cm]?[jt]sx?$/.test(file) ? [file] : [];
  });
}
const files = [...walk('src'), ...walk('scripts')];
function source(file: string) {
  return ts.createSourceFile(file, fs.readFileSync(file, 'utf8'), ts.ScriptTarget.Latest, true);
}
const broad = new Set([
  '@wayvo-ai/core/ui',
  '@wayvo-ai/core/pages',
  '@wayvo-ai/core/ui-orig',
  '@wayvo-ai/core/server/actions',
]);

describe('Exol import and action boundaries', () => {
  it('uses narrow public entrypoints only', () => {
    const offenders: string[] = [];
    for (const file of files) {
      const tree = source(file);
      function visit(node: ts.Node): void {
        if (ts.isImportDeclaration(node) && ts.isStringLiteral(node.moduleSpecifier)) {
          const specifier = node.moduleSpecifier.text;
          if (broad.has(specifier)) offenders.push(`${file}: ${specifier}`);
          if (specifier.includes('@wayvo-ai/core/dist/')) offenders.push(`${file}: deep dist import`);
        } else if (
          ts.isExportDeclaration(node) &&
          node.moduleSpecifier &&
          ts.isStringLiteral(node.moduleSpecifier) &&
          broad.has(node.moduleSpecifier.text)
        ) {
          offenders.push(`${file}: broad re-export`);
        } else if (ts.isModuleDeclaration(node) && ts.isStringLiteral(node.name) && broad.has(node.name.text)) {
          // core 1.8.0 removed these modules, so an augmentation of one silently augments nothing.
          offenders.push(`${file}: declare module ${node.name.text}`);
        } else if (
          ts.isCallExpression(node) &&
          ['import', 'require', 'vi.mock', 'vi.doMock', 'vi.importActual'].includes(node.expression.getText(tree))
        ) {
          const arg = node.arguments[0];
          if (arg && ts.isStringLiteral(arg) && broad.has(arg.text)) offenders.push(`${file}: ${arg.text}`);
        }
        ts.forEachChild(node, visit);
      }
      visit(tree);
    }
    expect(offenders).toEqual([]);
  });

  it('keeps test prebundling on narrow entrypoints', () => {
    const config = fs.readFileSync('vitest.config.ts', 'utf8');
    const include = config.slice(config.indexOf('include: ['), config.indexOf('],', config.indexOf('include: [')));
    expect(include).not.toMatch(/['"]@wayvo-ai\/core\/(ui|pages)['"]/);
  });

  it('has no application PageShell override to bypass, including renamed imports', () => {
    for (const file of files) {
      for (const node of source(file).statements) {
        if (!ts.isImportDeclaration(node) || !ts.isStringLiteral(node.moduleSpecifier)) continue;
        const bindings = node.importClause?.namedBindings;
        if (
          bindings &&
          ts.isNamedImports(bindings) &&
          bindings.elements.some((item) => (item.propertyName ?? item.name).text === 'PageShell')
        ) {
          expect(node.moduleSpecifier.text, file).toBe('@wayvo-ai/core/ui/components');
        }
      }
    }
    const name = 'tsconfig.json';
    const config = ts.parseConfigFileTextToJson(name, fs.readFileSync(name, 'utf8')).config;
    const paths = config.compilerOptions.paths;
    expect(paths['@wayvo-ai/core/ui-orig']).toBeUndefined();
    expect(paths['@wayvo-ai/core/ui']).toBeUndefined();
  });

  it('has no use server modules: registry handlers run through /api/action', () => {
    const actions = files.filter((file) => {
      for (const statement of source(file).statements) {
        if (!ts.isExpressionStatement(statement) || !ts.isStringLiteral(statement.expression)) break;
        if (statement.expression.text === 'use server') return true;
      }
      return false;
    });
    expect(actions).toEqual([]);
  });

  it('resolves copied shadcn imports (@/components/ui/*) to the single copy in core', () => {
    const { paths } = ts.parseConfigFileTextToJson('tsconfig.json', fs.readFileSync('tsconfig.json', 'utf8')).config
      .compilerOptions;
    expect(paths['@/components/ui/*']).toEqual(['./node_modules/@wayvo-ai/core/dist/components/ui/*']);
  });
});
