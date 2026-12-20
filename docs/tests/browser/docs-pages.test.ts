import assert from 'node:assert/strict';
import { mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { createServer } from 'node:http';
import type { AddressInfo } from 'node:net';
import { tmpdir } from 'node:os';
import { join, sep } from 'node:path';
import { after, before, test } from 'node:test';
import type { Browser } from 'playwright-core';
import { openPage, startBrowser, strayRequests } from '../browser.ts';
import { serveSite, siteDirectory, type SiteServer } from '../site-server.ts';

const pages = readdirSync(siteDirectory, { recursive: true, encoding: 'utf8' })
  .filter((file) => file.endsWith('index.html'))
  .map((file) => file.split(sep).join('/').replace(/index\.html$/, ''))
  .sort();

let browser: Browser;
let site: SiteServer;
before(async () => {
  [browser, site] = await Promise.all([startBrowser(), serveSite()]);
});
after(() => Promise.all([browser?.close(), site?.close()]));

test('the built site has all its pages', () => {
  assert.ok(pages.length >= 20, `found ${pages.length} pages in ${siteDirectory}`);
});

for (const path of pages) {
  test(`/${path} follows the policy and stays on the site`, async () => {
    const { page, recording } = await openPage(browser);
    const bytes: Record<string, number> = {};
    page.on('response', async (response) => {
      const kind = response.request().resourceType();
      bytes[kind] = (bytes[kind] ?? 0) + (await response.body()).length;
    });
    const response = await page.goto(site.url + path, { waitUntil: 'networkidle' });

    assert.equal(response?.status(), 200);
    // Served first, so it covers everything after it. Scripts may add to the live head later.
    assert.match((await response?.text()) ?? '', /<head><meta http-equiv="Content-Security-Policy"/);
    assert.deepEqual(recording.violations, []);
    assert.deepEqual(recording.errors, []);
    assert.deepEqual(strayRequests(recording, [site.url]), []);

    // A blocked inline style leaves the attribute in place but has no effect.
    const uncoloured = await page.locator('.astro-code [style*="color"]').evaluateAll(
      (spans) => spans.filter((span) => !(span as HTMLElement).style.color).length,
    );
    assert.equal(uncoloured, 0);

    if (path !== 'playground/') {
      // The editor alone is far larger than either limit.
      assert.ok((bytes.script ?? 0) < 8_000, `${bytes.script} bytes of JavaScript`);
      assert.ok((bytes.stylesheet ?? 0) < 20_000, `${bytes.stylesheet} bytes of CSS`);
      assert.equal(page.workers().length, 0);
    }
    await page.context().close();
  });
}

test('highlighted code has several colours', async () => {
  const { page } = await openPage(browser);
  await page.goto(`${site.url}getting-started/`);
  const colours = await page.locator('.astro-code span').evaluateAll(
    (spans) => new Set(spans.map((span) => getComputedStyle(span).color)).size,
  );
  assert.ok(colours > 3, `${colours} colours`);
  await page.context().close();
});

test('"On this page" follows the reader', async () => {
  const { page } = await openPage(browser, { viewport: { width: 1400, height: 800 } });
  await page.goto(`${site.url}reference/generator-options/`);
  const current = page.locator('.toc a[aria-current="location"]');
  const [first, last] = [page.locator('.toc a').first(), page.locator('.toc a').last()];
  await page.waitForSelector('.toc .toc-links[data-measured]');
  assert.equal(await current.textContent(), await first.textContent());
  await page.evaluate(() => window.scrollTo(0, document.documentElement.scrollHeight));
  await page.waitForFunction(() => document.querySelector('.toc a:last-of-type')?.ariaCurrent === 'location');
  assert.equal(await current.textContent(), await last.textContent());
  assert.equal(await page.locator('.toc .toc-marker').isVisible(), true);
  await page.context().close();
});

test('the recorder notices every kind of stray request', async () => {
  const elsewhere = createServer((_, response) => response.end('not readable without CORS'));
  await new Promise<void>((done) => elsewhere.listen(0, '127.0.0.1', done));
  const other = `127.0.0.1:${(elsewhere.address() as AddressInfo).port}`;
  const directory = mkdtempSync(join(tmpdir(), 'dartpollo-recorder-'));
  const strays = (from: string) => `fetch('http://${other}/${from}-fetch').catch(() => {});
    new WebSocket('ws://${other}/${from}-socket');`;
  const write = (name: string, text: string) => writeFileSync(join(directory, name), text);
  write('index.html', '<link rel="icon" href="data:,"><script src="page.js"></script>');
  write('page.js', `${strays('page')} navigator.sendBeacon('http://${other}/page-beacon');
    new Worker('worker.js'); setTimeout(() => { throw new Error('uncaught'); });`);
  write('worker.js', strays('worker'));
  write('blocked.html', `<meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'self'">
    <link rel="icon" href="data:,"><script src="blocked.js"></script><script>document.title = 'inline ran'</script>`);
  write('blocked.js', `fetch('http://${other}/page-fetch').catch(() => {});`);

  const local = await serveSite({ directory });
  try {
    const { page, recording } = await openPage(browser);
    await page.goto(local.url, { waitUntil: 'networkidle' });
    assert.deepEqual(strayRequests(recording, [local.url]).sort(), [
      `http://${other}/page-beacon`,
      `http://${other}/page-fetch`,
      `http://${other}/worker-fetch`,
      `ws://${other}/page-socket`,
      `ws://${other}/worker-socket`,
    ]);
    assert.ok(recording.errors.some((error) => error.includes('uncaught')));
    assert.ok(recording.errors.some((error) => error.includes('CORS')));
    assert.deepEqual(recording.violations, []);

    const blocked = await openPage(browser);
    await blocked.page.goto(`${local.url}blocked.html`, { waitUntil: 'networkidle' });
    assert.equal(await blocked.page.title(), '');
    assert.ok(blocked.recording.violations.some((text) => text.includes(`http://${other}/page-fetch`)));
    assert.ok(blocked.recording.violations.some((text) => text.includes('inline script')));
    await Promise.all([page.context().close(), blocked.page.context().close()]);
  } finally {
    await local.close();
    elsewhere.close();
    elsewhere.closeAllConnections();
    rmSync(directory, { recursive: true });
  }
});

test('the test server stays inside the site', async () => {
  for (const path of ['..%2f..%2fpackage.json', '%2e%2e%2fpackage.json', 'missing/', '%zz']) {
    assert.equal((await fetch(site.url + path)).status, 404, path);
  }
  assert.equal((await fetch(new URL('/', site.url))).status, 404);
});

test('the header and the home page name the version of this checkout', () => {
  const version = /^version:\s*(\S+)/m.exec(readFileSync(new URL('../../../packages/dartpollo_generator/pubspec.yaml', import.meta.url), 'utf8'))![1];
  for (const path of ['', 'getting-started/']) {
    assert.ok(readFileSync(join(siteDirectory, path, 'index.html'), 'utf8').includes(`<code>${version}</code>`), path);
  }
  assert.ok(readFileSync(join(siteDirectory, 'index.html'), 'utf8').includes(`Prerelease · ${version} · Dart`));
});
