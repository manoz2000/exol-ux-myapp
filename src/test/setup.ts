import { vi } from 'vitest';
import '@testing-library/jest-dom/vitest';

// `@wayvo-ai/core/ai` dist re-exports use extensionless paths that break under Node's native ESM loader
// in Vitest unless the package is fully pre-bundled. Tests mock `generateText` from `ai`; stub models here.
vi.mock('@wayvo-ai/core/ai', () => ({
  models: {
    'claude-haiku-4-5': {},
    'claude-sonnet-4-5': {},
  },
}));

// Mock @/auth to prevent module resolution issues in tests
vi.mock('@/auth', () => ({
  auth: vi.fn(() => Promise.resolve(null)),
  signIn: vi.fn(() => Promise.resolve()),
  signOut: vi.fn(() => Promise.resolve('/login')),
  hashPassword: vi.fn(),
  getUser: vi.fn(),
  getUserRoles: vi.fn(),
  isUserActive: vi.fn(),
  serverAuthorize: vi.fn(),
  handlers: {
    GET: vi.fn(),
    POST: vi.fn(),
  },
}));

// Mock session tracker to prevent "No client to shutdown" warnings during tests
vi.mock('@/lib/core/server/session-tracker', () => ({
  sessionTracker: {
    updateSessionAccess: vi.fn(),
    shutdown: vi.fn(),
    getStats: vi.fn(() => ({ totalSessions: 0, sessionsNeedingUpdate: 0 })),
  },
}));

// Only define ResizeObserver if it doesn't already exist in the global scope
if (typeof global.ResizeObserver === 'undefined') {
  class ResizeObserver {
    observe() {}
    unobserve() {}
    disconnect() {}
  }

  global.ResizeObserver = ResizeObserver;
}

// `Element` only exists under the jsdom environment; this setup file runs for every
// test file, including the node-environment default.
if (typeof Element !== 'undefined') {
  Element.prototype.scrollIntoView = vi.fn();
}

// Mock flubber library to prevent getTotalLength errors in tests
vi.mock('flubber', () => ({
  interpolate: vi.fn(() => vi.fn(() => 'M0 0')),
}));

// Suppress React act() warnings that occur due to async operations in useEffect
// These warnings are expected for components with async state updates and don't affect test functionality
const originalError = console.error;
console.error = (...args: any[]) => {
  const message = args[0];
  if (
    typeof message === 'string' &&
    message.includes('An update to') &&
    message.includes('inside a test was not wrapped in act(...)')
  ) {
    return;
  }
  originalError(...args);
};
