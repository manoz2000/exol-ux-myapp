/* Copyright (c) 2024-present Wayvo Corp. */

/**
 * Redirect `require('typescript')` / `import 'typescript'` to
 * `@typescript/typescript6` so eslint and other JS Compiler API consumers keep
 * working while the top-level `typescript` package is TypeScript 7 (native `tsc`).
 *
 * Usage: `node -r ./scripts/require-typescript6.cjs …`
 */
const Module = require('node:module');

const originalResolveFilename = Module._resolveFilename;

Module._resolveFilename = function resolveTypescript6(request, parent, isMain, options) {
  if (request === 'typescript') {
    return originalResolveFilename.call(this, '@typescript/typescript6', parent, isMain, options);
  }
  return originalResolveFilename.call(this, request, parent, isMain, options);
};
