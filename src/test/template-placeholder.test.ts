/* Copyright (c) 2024-present Wayvo Corp. */

import fs from 'node:fs';
import path from 'node:path';
import { describe, expect, it } from 'vitest';

// Spelled in two parts so this file does not match itself.
const PLACEHOLDER = `change${'Me'}`;
// The template's own package name: while package.json still carries it, this checkout IS the template and the
// placeholder is expected. Renaming the package is what turns the check on.
const TEMPLATE_PACKAGE_NAME = 'exol-ux-template';

const ROOTS = ['src', 'config', 'migrations', 'scripts', 'deploy', 'email-templates', '.github'];
const FILES = ['package.json', 'env.example.txt', 'Dockerfile', 'README.md'];
const TEXT = /\.(ts|tsx|js|mjs|cjs|json|ya?ml|sql|html|txt|sh|py)$/;

function* walk(dir: string): Generator<string> {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const file = path.join(dir, entry.name);
    if (entry.isDirectory()) yield* walk(file);
    else if (TEXT.test(entry.name)) yield file;
  }
}

/** Every `file:line` that still holds the placeholder app id. */
function placeholderUses(): string[] {
  const files = [...ROOTS.filter((root) => fs.existsSync(root)).flatMap((root) => [...walk(root)]), ...FILES];
  return files.flatMap((file) =>
    fs.existsSync(file)
      ? fs
          .readFileSync(file, 'utf8')
          .split('\n')
          .flatMap((line, index) => (line.includes(PLACEHOLDER) ? [`${file}:${index + 1}`] : []))
      : [],
  );
}

describe('template placeholder app id', () => {
  const isTemplate = JSON.parse(fs.readFileSync('package.json', 'utf8')).name === TEMPLATE_PACKAGE_NAME;

  it.skipIf(isTemplate)('is replaced everywhere once the app has its own package name', () => {
    expect(placeholderUses()).toEqual([]);
  });

  // Keeps the scan honest: in the template it must find the three places the id lives.
  it.runIf(isTemplate)('is found by the scan while this is still the template', () => {
    const files = new Set(placeholderUses().map((use) => use.split(':')[0]));
    expect(files).toContain('src/lib/common/app-id.ts');
    expect(files).toContain('config/default.yml');
    expect(files).toContain('migrations/20261118_permission_grants_assistant.sql');
  });
});
