/* Copyright (c) 2024-present Wayvo Corp. */

import { expect, test as setup } from '@playwright/test';
import { AUTH_STATE } from './paths';

/**
 * Signs in once and saves the session for every other spec. Against a local dev server with `AUTO_LOGIN_USER`
 * the app is already signed in and there is no form; against a deployed environment the form is filled from
 * `E2E_USERNAME` / `E2E_PASSWORD`.
 */
setup('sign in', async ({ page }) => {
  await page.goto('/');
  const signIn = page.getByTestId('sign-in-button');
  const shell = page.locator('[data-sidebar="sidebar"]').first();
  await expect(signIn.or(shell)).toBeVisible();

  if (await signIn.isVisible()) {
    const username = process.env.E2E_USERNAME;
    const password = process.env.E2E_PASSWORD;
    if (!username || !password) throw new Error('The app asks for a sign-in: set E2E_USERNAME and E2E_PASSWORD.');
    await page.getByTestId('email-input').fill(username);
    await page.getByTestId('password-input').fill(password);
    await signIn.click();
    await expect(shell).toBeVisible();
  }

  const baseURL = setup.info().project.use.baseURL ?? '';
  expect(page.url(), 'still on the app, not sent to an external identity provider').toContain(baseURL);
  await page.context().storageState({ path: AUTH_STATE });
});
