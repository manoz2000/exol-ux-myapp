/* Copyright (c) 2024-present Wayvo Corp. */

import { expect, type Locator, type Page } from '@playwright/test';

/**
 * Helpers for the Exol list pages (core `PageLayoutTemplate` with a KPI card strip). The specs run against live
 * QA data, so they never assume IDs or counts: they read what the page shows and check it is consistent (a card's
 * count is the rows it gives, the peek shows the row that was clicked, the full page shows the peeked record).
 */

/** Parses a formatted count such as "1,234"; `null` for the em dash shown before the counts load. */
function parseCount(text: string): number | null {
  const digits = text.replace(/[^\d]/g, '');
  return digits ? Number(digits) : null;
}

export class ListPage {
  constructor(
    readonly page: Page,
    readonly path: string,
  ) {}

  async goto(hash = ''): Promise<void> {
    await this.page.goto(`${this.path}${hash ? `#${hash}` : ''}`);
    await this.waitForLoaded();
  }

  /**
   * The footer shows "N row(s)" once the table query has finished (a spinner while it runs). A refused read never
   * gets there: the per-user DataSource read limit (core `dsRead`, 60 a minute) is the one a test run can exhaust,
   * so that toast fails the test at once, by name, instead of after the timeout.
   */
  async waitForLoaded(): Promise<void> {
    const loaded = this.page.getByTestId('page-row-count');
    const rateLimited = this.page.getByText(/^Too many requests/).first();
    await expect(loaded.or(rateLimited)).toBeVisible();
    if (await rateLimited.isVisible()) {
      throw new Error(`Rate limited: ${await rateLimited.innerText()} (core dsRead, per user per minute)`);
    }
  }

  /** The total row count the table reports in its footer. */
  async rowCount(): Promise<number> {
    await this.waitForLoaded();
    const text = await this.page.getByTestId('page-row-count').innerText();
    const count = parseCount(text);
    if (count == null) throw new Error(`Unreadable row count: "${text}"`);
    return count;
  }

  /** A KPI filter card, by its label ("Total", "In transit", …). */
  card(label: string): Locator {
    return this.page.getByRole('button', { name: new RegExp(`^${label}\\b`) });
  }

  /** The number on a card, once the counts have loaded. */
  async cardCount(label: string): Promise<number> {
    const card = this.card(label);
    await expect.poll(async () => parseCount(await card.innerText())).not.toBeNull();
    return parseCount(await card.innerText()) as number;
  }

  /** The table's data rows on the current page. */
  rows(): Locator {
    return this.page.locator('tbody tr');
  }

  /** The body of the read-only peek sheet a row click opens (its header only repeats the page title). */
  sheet(): Locator {
    return this.page.getByTestId('edit-sheet-body');
  }

  /** The record the peek shows: the first level-2 heading in its body (the ASN or appointment number). */
  async peekRecordId(): Promise<string> {
    const heading = this.sheet().getByRole('heading', { level: 2 }).first();
    await expect(heading).toBeVisible();
    return (await heading.innerText()).trim();
  }

  /** Clicking a card shows exactly the rows it counted, and marks it active in the URL. */
  async expectCardFilters({ label, kpi }: { label: string; kpi: string }): Promise<void> {
    const expected = await this.cardCount(label);
    await this.card(label).click();
    await expect(this.card(label)).toHaveAttribute('aria-pressed', 'true');
    await expect(this.page).toHaveURL(new RegExp(`kpi=${kpi}`));
    await expect.poll(() => this.rowCount(), { message: `${label} card count vs table rows` }).toBe(expected);
  }
}
