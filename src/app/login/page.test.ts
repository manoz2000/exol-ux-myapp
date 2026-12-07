import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
const mocks = vi.hoisted(() => ({
  auth: vi.fn(),
  redirect: vi.fn((url: string) => {
    throw new Error(`redirect:${url}`);
  }),
  publicI18n: { locale: 'en', messages: {} },
}));
vi.mock('@wayvo-ai/core/auth', () => ({ auth: mocks.auth }));
vi.mock('next/navigation', () => ({ redirect: mocks.redirect }));
// The page wraps its content in core's sign-in translations; the server barrel would load core's
// whole server graph, so the language resolution is stubbed here.
vi.mock('@wayvo-ai/core/server', () => ({ getPublicI18n: async () => mocks.publicI18n }));
vi.mock('@wayvo-ai/core/i18n', () => ({ PublicIntlProvider: ({ children }: { children: unknown }) => children }));
vi.mock('./page-content', () => ({ LoginPageContent: () => null }));
import { PublicIntlProvider } from '@wayvo-ai/core/i18n';
import LoginPage from './page';
import { LoginPageContent } from './page-content';
/** The login content inside the page's translation provider. */
const content = (page: Awaited<ReturnType<typeof LoginPage>>) => page?.props.children;
beforeEach(() => {
  vi.clearAllMocks();
  vi.stubEnv('CLOUDIO_LOGIN_URL', '');
  for (const name of ['OIDC_ISSUER', 'OIDC_CLIENT_ID', 'OIDC_CLIENT_SECRET', 'OIDC_LABEL']) {
    vi.stubEnv(name, '');
  }
});
afterEach(() => vi.unstubAllEnvs());
describe('custom login routing', () => {
  it('redirects an authenticated user to the requested source before external login', async () => {
    mocks.auth.mockResolvedValue({ user: {} });
    vi.stubEnv('CLOUDIO_LOGIN_URL', 'https://login.example.com');
    await expect(LoginPage({ searchParams: Promise.resolve({ sourceUrl: '/inbound' }) })).rejects.toThrow(
      'redirect:/inbound',
    );
    expect(mocks.auth).toHaveBeenCalledWith(true);
  });
  it('defaults an authenticated user to home', async () => {
    mocks.auth.mockResolvedValue({ user: {} });
    await expect(LoginPage({ searchParams: Promise.resolve({}) })).rejects.toThrow('redirect:/');
  });
  it('uses configured external login for anonymous users', async () => {
    mocks.auth.mockResolvedValue(null);
    vi.stubEnv('CLOUDIO_LOGIN_URL', 'https://login.example.com');
    await expect(LoginPage({ searchParams: Promise.resolve({}) })).rejects.toThrow(
      'redirect:https://login.example.com',
    );
  });
  it('retains the Exol login content', async () => {
    mocks.auth.mockResolvedValue(null);
    const result = await LoginPage({ searchParams: Promise.resolve({}) });
    expect(result?.type).toBe(PublicIntlProvider);
    expect(result?.props.i18n).toBe(mocks.publicI18n);
    expect(content(result)?.type).toBe(LoginPageContent);
    expect(content(result)?.props.oidcLabel).toBeUndefined();
  });
  it('offers OIDC sign-in once the provider is configured', async () => {
    mocks.auth.mockResolvedValue(null);
    vi.stubEnv('OIDC_ISSUER', 'https://exol.okta.com');
    vi.stubEnv('OIDC_CLIENT_ID', 'client');
    vi.stubEnv('OIDC_CLIENT_SECRET', 'secret');
    const result = await LoginPage({ searchParams: Promise.resolve({}) });
    expect(content(result)?.props.oidcLabel).toBe('Sign in with Okta');
    vi.stubEnv('OIDC_LABEL', 'Sign in with Exol SSO');
    const relabeled = await LoginPage({ searchParams: Promise.resolve({}) });
    expect(content(relabeled)?.props.oidcLabel).toBe('Sign in with Exol SSO');
  });
});
