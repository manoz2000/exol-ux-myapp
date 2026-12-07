/* Copyright (c) 2024-present Wayvo Corp. */

/**
 * Setup for the `browser` Vitest project (`*.browser.test.tsx`), which runs in Chromium rather
 * than Node.
 *
 * Deliberately does not share `setup.ts`: that file stubs `ResizeObserver` and `scrollIntoView`
 * for jsdom and carries suite-wide mocks written for Node/jsdom tests, and those would mask the
 * real APIs this project exists to exercise. The stylesheet is loaded so Tailwind classes produce
 * real layout — widths, wrapping, `pointer-events` — which is what these tests assert on. Mock
 * what a component needs at its own module boundary, inside the test file.
 */
import 'vitest-browser-react';
import '@/app/globals.css';
import { installTestI18n } from '@wayvo-ai/core/testing';

// Next polyfills `process` in the browser; Vite does not. Code reachable from the
// `@wayvo-ai/core/ui/*` entrypoints (next/navigation, next/link, Redux Toolkit, jotai, …) reads
// `process.env` while its module loads, so without this they fail to import with
// "process is not defined". Setup files run before the test file's imports are evaluated.
const browserGlobal = globalThis as unknown as { process?: { env: Record<string, string | undefined> } };
browserGlobal.process ??= { env: { NODE_ENV: 'test' } };

// Core components rendered without `WayvoIntlProvider` (`PageLayout`, …) read core's English
// catalogs instead of reporting `[i18n] catalog "core.base" is not loaded on ""` and rendering key
// paths. `vitest.config.ts` aliases `server-only` so these server-side catalogs load here.
installTestI18n();
