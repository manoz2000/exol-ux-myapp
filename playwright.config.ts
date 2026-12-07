import { defineConfig, devices } from '@playwright/test';
import dotenv from 'dotenv';
import { AUTH_STATE } from './e2e/support/paths';

dotenv.config({ path: '.env.local', debug: false, quiet: true });

/**
 * See https://playwright.dev/docs/test-configuration.
 */
export default defineConfig({
  testDir: './e2e',
  /* Run tests in files in parallel */
  fullyParallel: true,
  /* Fail the build on CI if you accidentally left test.only in the source code. */
  forbidOnly: !!process.env.CI,
  /* Retry on CI only */
  retries: process.env.CI ? 2 : 0,
  /* One at a time: every spec reads as the same signed-in user, whose per-DataSource read limit (core `dsRead`,
     60 a minute) the run must stay under. e2e/support/test.ts paces the tests against it, and assumes one worker. */
  workers: 1,
  /* Reporter to use. See https://playwright.dev/docs/test-reporters */
  reporter: process.env.CI ? [['github'], ['html', { open: 'never' }]] : 'html',

  timeout: 180001,
  /* Shared settings for all the projects below. See https://playwright.dev/docs/api/class-testoptions. */
  use: {
    /* Base URL to use in actions like `await page.goto('/')`. */
    /* E2E_BASE_URL points the suite at a deployed environment (QA); the default is the local dev server. */
    baseURL: process.env.E2E_BASE_URL ?? 'http://localhost:3000',
    /* Collect trace when retrying the failed test. See https://playwright.dev/docs/trace-viewer */
    trace: 'on-first-retry',

    actionTimeout: 60000,

    /* Screenshot settings for visual regression testing */
    screenshot: 'only-on-failure',
  },
  expect: {
    timeout: 60000,
    /* Configure visual comparison settings */
    toHaveScreenshot: {
      maxDiffPixels: 100,
      threshold: 0.2,
      animations: 'disabled',
    },
  },

  /* Configure projects for major browsers */
  projects: [
    // {
    //   name: 'chromium',
    //   use: { ...devices['Desktop Chrome'], baseURL: 'http://localhost:3000' },
    // },

    // {
    //   name: 'firefox',
    //   use: { ...devices['Desktop Firefox'] },
    // },

    // {
    //   name: 'webkit',
    //   use: { ...devices['Desktop Safari'] },
    // },

    /* Test against mobile viewports. */
    // {
    //   name: 'Mobile Chrome',
    //   use: { ...devices['Pixel 5'] },
    // },
    // {
    //   name: 'Mobile Safari',
    //   use: { ...devices['iPhone 12'] },
    // },

    /* Test against branded browsers. */
    // {
    //   name: 'Microsoft Edge',
    //   use: { ...devices['Desktop Edge'], channel: 'msedge' },
    // },
    /* Signs in once and saves the session (e2e/support/auth.setup.ts); every spec starts signed in. */
    { name: 'setup', testMatch: /.*\.setup\.ts/ },
    {
      name: 'chromium',
      use: { ...devices['Desktop Chrome'], storageState: AUTH_STATE },
      dependencies: ['setup'],
    },
  ],

  // /* Run your local dev server before starting the tests */
  // webServer: {
  //   command: 'pnpm start',
  //   url: 'http://localhost:3000',
  //   reuseExistingServer: true,
  // },
});
