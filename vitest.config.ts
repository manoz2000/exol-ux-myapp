import { defineConfig } from 'vitest/config';
import type {} from '@vitest/browser-playwright';
import { playwright } from '@vitest/browser-playwright';
import { SERVER_ONLY_STUB } from '@wayvo-ai/core/vitest';
import tailwindcss from '@tailwindcss/postcss';
import react from '@vitejs/plugin-react';
import tsconfigPaths from 'vite-tsconfig-paths';
import { realpathSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = dirname(__filename);

// Must be recursive globs: setting `exclude` replaces Vitest's defaults, so bare
// names like 'node_modules' only match at the root and nested node_modules (e.g.
// inside git worktrees under .claude/worktrees) get scanned for third-party tests.
const EXCLUDE = [
  '**/node_modules/**',
  '**/dist/**',
  '**/build/**',
  '**/public/**',
  '**/e2e/**',
  '**/.next/**',
  '**/.claude/**',
];

const BROWSER_TESTS = 'src/**/*.browser.test.{ts,tsx}';

// @wayvo-ai/core loads these with `import(/* @vite-ignore */ name)` (its `lib/markdown`). The
// browser project pre-bundles core into `node_modules/.vite`, so the bare specifier is then
// resolved from this app's root — where pnpm's strict layout exposes only the app's own direct
// dependencies, not core's. An app that does not declare all three fails every test that imports
// the `@wayvo-ai/core/ui` barrel with "Failed to resolve import". Point them at the copies core
// itself resolves (its siblings in the pnpm store), so no app has to mirror core's dependencies.
const CORE_DIR = realpathSync(resolve(__dirname, 'node_modules/@wayvo-ai/core'));
const CORE_LAZY_DEPS = ['streamdown', 'react-markdown', 'remark-gfm'].map((name) => ({
  find: name,
  replacement: resolve(CORE_DIR, '../..', name),
}));

// Next compiles a client import of a `'use server'` module into a server-action reference; Vite has
// no such transform, so the module itself — `node:fs`, `pg`, `@/auth` — is bundled into the browser
// and crashes on load ("global is not defined"). Feature entrypoints such as `ui/auth` reach several,
// so without this no test can import them. Replace each
// one with same-named stubs that throw when called: a test that needs an action mocks it.
/** True when the module's first statement is the `'use server'` directive (leading comments allowed). */
function isServerActionModule(code: string): boolean {
  let head = code.slice(0, 2000).trimStart();
  while (head.startsWith('/*') || head.startsWith('//')) {
    const end = head.startsWith('/*') ? head.indexOf('*/') : head.indexOf('\n');
    if (end === -1) return false;
    head = head.slice(end + (head.startsWith('/*') ? 2 : 1)).trimStart();
  }
  return head.startsWith("'use server'") || head.startsWith('"use server"');
}
const EXPORTED_NAME = /^export\s+(?:async\s+)?(?:function\*?|const|let|var)\s+([A-Za-z_$][\w$]*)/gm;
const stubServerActions = {
  name: 'wayvo:stub-server-actions',
  transform(code: string, id: string) {
    if (!isServerActionModule(code)) return null;
    const names = [...code.matchAll(EXPORTED_NAME)].map((m) => m[1]);
    const fail = `(name) => async () => { throw new Error('Server action "' + name + '" (${id.split('/node_modules/').pop()}) was called in a browser test. Mock it with vi.mock.'); }`;
    const lines = [`const __stub = ${fail};`, ...names.map((n) => `export const ${n} = __stub(${JSON.stringify(n)});`)];
    if (/^export\s+default\b/m.test(code)) lines.push(`export default __stub('default');`);
    return { code: lines.join('\n'), map: null };
  },
};

// Some apps map `@wayvo-ai/core/ui` (or `ui-orig`, behind an app wrapper barrel) to a file inside
// core's `dist` through tsconfig `paths`. Followed literally, that serves core's ~900 dist files
// raw instead of the pre-bundled copy, and Vite does not convert CommonJS packages imported from
// inside node_modules — the barrel then dies on "does not provide an export named 'default'".
// Send any mapping that lands on a core barrel index back through the package's `exports`, which
// resolves to the pre-bundled dependency. App-local wrapper barrels are still honoured.
const CORE_BARREL_FILE = /\/@wayvo-ai\/core\/dist\/wayvo-exports\/core\/(.+?)\/index(?:\.js)?(?:\?.*)?$/;
type VitePlugin = ReturnType<typeof tsconfigPaths>;
function coreBarrelsViaPackageExports(plugin: VitePlugin): VitePlugin {
  const hook = plugin.resolveId;
  const handler = typeof hook === 'function' ? hook : hook?.handler;
  if (!handler) return plugin;
  const resolveId: typeof handler = async function (id, importer, options) {
    const resolved = await handler.call(this, id, importer, options);
    const file = typeof resolved === 'string' ? resolved : resolved?.id;
    const barrel = file?.match(CORE_BARREL_FILE)?.[1];
    if (!barrel) return resolved;
    return this.resolve(`@wayvo-ai/core/${barrel}`, importer, { ...options, skipSelf: true });
  };
  return { ...plugin, resolveId: typeof hook === 'function' || !hook ? resolveId : { ...hook, handler: resolveId } };
}

export default defineConfig({
  plugins: [react()],
  resolve: {
    alias: {
      '~': resolve(__dirname, 'node_modules/@wayvo-ai/core/src'),
    },
  },
  test: {
    globals: true,
    // Vitest's 5s default is a local number. The `browser` project puts Chromium and Vite's
    // dependency optimizer beside the unit tests, and on a cold cache (CI, always) a unit test that
    // only awaits a dynamic `import()` was pushed past 5s. This lifts the floor; a test that passes
    // its own timeout still wins. Same value and reason as @wayvo-ai/core's config.
    testTimeout: 30_000,
    hookTimeout: 30_000,
    exclude: EXCLUDE,
    projects: [
      {
        extends: true,
        plugins: [tsconfigPaths()],
        test: {
          name: 'unit',
          // jsdom is constructed once per test file and dominates the run; none of the 3 test
          // files touch the DOM, so the default is node. A DOM-needing file opts in with a
          // `// @vitest-environment jsdom` docblock at the top; miss one and it fails loudly
          // on `document`.
          environment: 'node',
          exclude: [...EXCLUDE, BROWSER_TESTS],
          setupFiles: [`${__dirname}/src/test/setup.ts`],
        },
      },
      {
        // Component and hook tests run in real Chromium — layout, hit-testing, pointer capture,
        // ResizeObserver and portals behave as they do for a user, which jsdom cannot offer.
        // Opt in by naming the file `*.browser.test.tsx`.
        extends: true,
        // `postcss.config.mjs` turns Tailwind off under NODE_ENV=test (jsdom has no use for it);
        // this project asserts on real layout, so it wires the plugin in directly.
        css: { postcss: { plugins: [tailwindcss({ base: __dirname })] } },
        plugins: [coreBarrelsViaPackageExports(tsconfigPaths())],
        // `installTestI18n` (setup.browser.ts) loads core's English catalogs from its server modules,
        // which `import 'server-only'`; that package throws anywhere but a React Server Component.
        resolve: { alias: [...CORE_LAZY_DEPS, { find: 'server-only', replacement: SERVER_ONLY_STUB }] },
        // Vite pre-bundles the dependencies its first scan finds. One it only meets mid-run triggers
        // a re-optimize and a full reload, which fails the test files importing at that moment — on
        // a cold cache, which CI always has. These are what nearly every component reaches (core's
        // client barrels, `cn()`, icons, date helpers, Next's client entry points). If "Vite
        // unexpectedly reloaded a test" ever appears, add the package it names here.
        optimizeDeps: {
          rolldownOptions: { plugins: [stubServerActions] },
          include: [
            '@wayvo-ai/core/client',
            '@wayvo-ai/core/common',
            '@wayvo-ai/core/ui/providers',
            '@wayvo-ai/core/hooks',
            '@wayvo-ai/core/headless/table',
            '@wayvo-ai/core/ui/components',
            '@wayvo-ai/core/ui/chat',
            '@wayvo-ai/core/ui/notifications',
            '@wayvo-ai/core/ui/page-layout',
            '@wayvo-ai/core/ui/smart-search',
            '@wayvo-ai/core/ui/navigation',
            '@wayvo-ai/core/ds',
            '@wayvo-ai/core/server',
            'clsx',
            'date-fns',
            'date-fns-tz',
            'lucide-react',
            'next/dynamic',
            'next/image',
            'next/link',
            'next/navigation',
            'react-markdown',
            'remark-gfm',
            'streamdown',
            'tailwind-merge',
          ],
        },
        test: {
          name: 'browser',
          include: [BROWSER_TESTS],
          setupFiles: [`${__dirname}/src/test/setup.browser.ts`],
          css: { include: [/.+/] },
          browser: {
            enabled: true,
            provider: playwright(),
            headless: true,
            viewport: { width: 1280, height: 800 },
            instances: [{ browser: 'chromium' }],
          },
        },
      },
    ],
  },
});
