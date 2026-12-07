---
name: wayvo-testing-patterns
description: Testing patterns for Vitest unit tests, Vitest browser-mode component/hook tests (real Chromium), and Playwright e2e tests. Use when writing tests, creating test fixtures, mocking dependencies, or setting up e2e test automation.
---

> **App-specific overrides:** this skill is synced from `@wayvo-ai/core` — do not edit it in an
> app. This repo's own conventions live in `.cursor/rules/project.mdc`, which wins on conflict.

# Wayvo Testing Patterns

The full guide, with examples, how the browser project is wired for core, and the browser-mode
gotchas checklist, is `.cursor/rules/testing-pattern.mdc`. Read it before writing or debugging a
test. The essentials:

- **Pure logic** (functions, reducers, server modules, actions, DataSources): `<name>.test.ts` next
  to the source, Vitest `unit` project (Node).
- **Anything that renders React** (component, page, hook via `renderHook`): a NEW test is always
  `<name>.browser.test.tsx`, Vitest `browser` project (real Chromium with the app's stylesheet,
  `vitest-browser-react`, `page` from `vitest/browser`). Never `@testing-library/react` + jsdom for
  a new file; existing jsdom tests stay until substantially rewritten. jsdom misses layout, portals,
  pointer capture and `ResizeObserver`, so real bugs pass there.
- **Browser-mode traps:** string locators and `toHaveTextContent` are EXACT (use `{ exact: false }`,
  a regex, or `toMatchTextContent`); a `vi.mock` factory must spread `importOriginal()` or the
  missing export is a `SyntaxError`; `renderHook` is async; core's server actions are stubbed to
  throw, so mock any the component calls; a dependency Vite meets mid-run needs
  `optimizeDeps.include` in `vitest.config.ts`. `src/test/core-barrels.browser.test.ts` is the
  canary for core upgrades: fix the layer, never delete it.
- **Server actions:** call the definition's `handler` with a mock `PgPoolClient` and a session.
  `@wayvo-ai/core/server` and `@wayvo-ai/core/ds` do not load in the `unit` project: mock them
  with a full factory (`defineAction: (d) => d`, `authorize: vi.fn(() => true)`, …), never
  `importOriginal`. A hand-built session fails every permission check.
- **E2E:** Playwright in `e2e/`; mock `/api/action` with `page.route`. Wait on `load`, never
  `networkidle` (pages hold SSE open).
- **Fixture ids:** `generateUUID()` (UUIDv7) from `@wayvo-ai/core/common`, never `uuid`.
- **Commands:** `pnpm test --run` (both projects, what CI runs), `pnpm test:browser`,
  `pnpm test:e2e`. First browser run: `pnpm exec playwright install chromium`.
