import { chromium, type Browser, type BrowserContextOptions, type LaunchOptions, type Page } from 'playwright-core';

/** Everything a browser context did on the network, and what went wrong. */
export interface Recording {
  /**
   * Address of every request, websocket and beacon from pages and workers.
   * A fetch the content security policy blocks appears only in `violations`.
   * Chrome does not report its own favicon request.
   */
  requests: string[];
  /** Console messages about the content security policy. */
  violations: string[];
  /** Other console errors and uncaught errors, workers included. */
  errors: string[];
}

/** Starts the installed Chrome without a window. Nothing is downloaded. */
export const startBrowser = (options: LaunchOptions = {}): Promise<Browser> =>
  chromium.launch({ channel: 'chrome', ...options });

/** Opens a page in a new, empty profile and records it from before its first request. */
export async function openPage(
  browser: Browser,
  options: BrowserContextOptions = {},
): Promise<{ page: Page; recording: Recording }> {
  const context = await browser.newContext(options);
  const recording: Recording = { requests: [], violations: [], errors: [] };
  const log = (message: { type(): string; text(): string }) => {
    if (message.text().includes('Content Security Policy')) recording.violations.push(message.text());
    else if (message.type() === 'error') recording.errors.push(message.text());
  };
  context.on('request', (request) => recording.requests.push(request.url()));
  context.on('console', log);
  context.on('weberror', (error) => recording.errors.push(String(error.error())));
  context.on('page', (page) => {
    page.on('websocket', (socket) => recording.requests.push(socket.url()));
    page.on('worker', (worker) => worker.on('console', log));
  });
  return { page: await context.newPage(), recording };
}

/** Requests that went anywhere but `allowed`, a list of addresses that each end in `/`. */
export const strayRequests = ({ requests }: Recording, allowed: string[]): string[] =>
  requests.filter((url) => !/^(data|blob):/.test(url) && !allowed.some((prefix) => url.startsWith(prefix)));
