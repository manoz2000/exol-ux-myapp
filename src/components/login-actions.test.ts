import { expect, it, vi } from 'vitest';
const actions = vi.hoisted(() => ({
  authenticateAction: vi.fn(),
  requestPasswordResetAction: vi.fn(),
  changePasswordAction: vi.fn(),
  isValidPasswordResetTokenAction: vi.fn(),
}));
vi.mock('@wayvo-ai/core/server/actions/login', () => ({ authenticateAction: actions.authenticateAction }));
vi.mock('@wayvo-ai/core/server/actions/password-reset', () => ({
  requestPasswordResetAction: actions.requestPasswordResetAction,
  changePasswordAction: actions.changePasswordAction,
  isValidPasswordResetTokenAction: actions.isValidPasswordResetTokenAction,
}));
it('forwards the original login action identities without adding RPC wrappers', async () => {
  const shim = await import('./login-actions');
  for (const name of Object.keys(actions) as (keyof typeof actions)[]) expect(shim[name]).toBe(actions[name]);
});
