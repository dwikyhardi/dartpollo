import type { Browser, Page } from 'playwright-core';
import { openPage } from './browser.ts';

export interface OpenOptions {
  /** A share link's part after `#`, without the `#`. */
  hash?: string;
  /** Milliseconds the generator may take for one run. */
  timeLimit?: number;
  /** The generator leaves every request that holds this text unanswered, so the time limit stops it. */
  unanswered?: string;
}

/** Opens the playground in a new, empty profile and waits for its first result. */
export async function openPlayground(browser: Browser, site: string, { hash, timeLimit, unanswered }: OpenOptions = {}) {
  const { page, recording } = await openPage(browser, { permissions: ['clipboard-read', 'clipboard-write'] });
  if (timeLimit) {
    await page.route(`${site}playground/`, async (route) => {
      const response = await route.fetch();
      const body = (await response.text()).replace('<div id="playground"', `$& data-time-limit="${timeLimit}"`);
      await route.fulfill({ response, body });
    });
  }
  if (unanswered) {
    // Runs before the generator sets `onmessage`, so it can stop a request from reaching it.
    const ignore = `self.addEventListener('message', (event) => {
      if (String(event.data).includes(${JSON.stringify(unanswered)})) event.stopImmediatePropagation();
    });\n`;
    await page.route(/\/_astro\/generator\.[\w-]+\.js$/, async (route) => {
      const response = await route.fetch();
      await route.fulfill({ response, body: ignore + (await response.text()) });
    });
  }
  await page.goto(`${site}playground/${hash ? `#${hash}` : ''}`);
  await ready(page);
  return { page, recording, close: () => page.context().close() };
}

/** Waits until the generator has answered for the first time. */
export const ready = (page: Page) => page.locator('#playground[data-ready]').waitFor({ state: 'attached' });

/** Replaces the text of an editor. Its tab must be open. */
export async function type(page: Page, editor: string, text: string): Promise<void> {
  const box = page.getByRole('textbox', { name: editor, exact: true });
  await box.click();
  await page.keyboard.press('ControlOrMeta+a');
  if (text) await page.keyboard.insertText(text);
  else await page.keyboard.press('Delete');
}

/** What an editor shows. It draws only the visible lines, so use this for short texts. */
export const shown = (page: Page, editor: string) =>
  page.getByRole('textbox', { name: editor, exact: true }).locator('.cm-line').allTextContents();
