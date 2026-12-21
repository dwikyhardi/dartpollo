// Everything the playground sends, and everything it must not send.
import assert from 'node:assert/strict';
import { after, before, beforeEach, test } from 'node:test';
import type { Browser, Page } from 'playwright-core';
import { defaultOptions } from '../../src/playground/build-yaml.ts';
import { encodeShare } from '../../src/playground/share.ts';
import type { Shared } from '../../src/playground/types.ts';
import { startBrowser, strayRequests } from '../browser.ts';
import { startGraphqlServer, trickyText } from '../graphql-server.ts';
import { openPlayground, ready, shown, type } from '../playground.ts';
import { serveSite, type SiteServer } from '../site-server.ts';

const schema = `type Query { viewer(first: Int): User! }
type Mutation { rename(login: String!): User! }
type User { id: ID! login: String! }`;
// Laid out the way the generator prints it, which is what the page sends.
const viewer = `query Viewer($first: Int) {
  viewer(first: $first) {
    id
    login
  }
}`;
const rename = 'mutation Rename($login: String!) { rename(login: $login) { login } }';

let browser: Browser;
let site: SiteServer;
let server: Awaited<ReturnType<typeof startGraphqlServer>>;
before(async () => {
  [browser, site, server] = await Promise.all([startBrowser(), serveSite(), startGraphqlServer()]);
});
after(() => Promise.all([browser?.close(), site?.close(), server?.close()]));
beforeEach(() => {
  server.requests.length = 0;
});

/** Operations the server received, without the browser's own CORS questions. */
const received = () => server.requests.filter(({ method }) => method !== 'OPTIONS');
const paths = () => received().map(({ path }) => path);

async function open(hash?: string) {
  const opened = await openPlayground(browser, site.url, { hash });
  // Otherwise every click waits for the page's smooth scrolling.
  await opened.page.emulateMedia({ reducedMotion: 'reduce' });
  opened.page.setDefaultTimeout(15_000);
  return opened;
}

const openShared = async (shared: Partial<Shared> = {}) =>
  open(await encodeShare({ schema, operations: viewer, fragments: '', options: defaultOptions, ...shared }));

/** Opens the page with the test schema and an address typed by the visitor. */
async function openAt(path: string, shared: Partial<Shared> = {}) {
  const opened = await openShared(shared);
  await opened.page.locator('#endpoint').fill(server.origin + path);
  return opened;
}

const run = (page: Page) => page.locator('#run').click();
const answered = (page: Page, text: RegExp) => page.locator('#response-status', { hasText: text }).waitFor();
const text = async (page: Page, selector: string) => (await page.locator(selector).textContent()) ?? '';
const response = async (page: Page) => (await shown(page, 'Response')).join('\n');
const answer = (page: Page, choice: string) => page.locator('#ask').getByRole('button', { name: choice, exact: true }).click();
const storage = (page: Page) => page.evaluate(() => JSON.stringify([{ ...localStorage }, { ...sessionStorage }, document.cookie]));
const headerRows = (page: Page) => page.locator('#headers .header-row');

async function addHeader(page: Page, name: string, value: string) {
  await page.locator('#add-header').click();
  const row = headerRows(page).last();
  await row.getByLabel('Header name', { exact: true }).fill(name);
  await row.getByLabel('Header value', { exact: true }).fill(value);
  return row;
}

/** Nothing from a server became part of the page or ran in it. */
async function staysText(page: Page, violations: string[]) {
  assert.equal(await page.locator('#playground :is(script, img, iframe, h1:not(.intro h1))').count(), 0);
  assert.equal(await page.evaluate(() => 'hacked' in window), false);
  assert.deepEqual(violations, []);
}

// --- Run ----------------------------------------------------------------------

test('Run sends a query with its variables and shows status, time and response beside the types', async () => {
  const { page, close } = await openAt('/graphql', { variables: '{"first": 1}' });
  await page.context().addCookies([{ name: 'session', value: 'test-value', url: server.origin }]);
  await run(page);
  await answered(page, /^Status 200 OK · \d+ ms · \d+ characters$/);

  assert.deepEqual(JSON.parse(await response(page)), { data: { viewer: { id: 'user-1', login: 'octocat' } } });
  assert.match((await shown(page, 'Generated Dart')).join('\n'), /class Viewer\$Query\$User /);
  assert.equal(received().length, 1);
  const [{ method, headers, body }] = received();
  assert.equal(method, 'POST');
  assert.deepEqual(JSON.parse(body), { query: viewer, operationName: 'Viewer', variables: { first: 1 } });
  assert.equal(headers['content-type'], 'application/json');
  assert.equal(headers.cookie, undefined);
  assert.equal(headers.referer, undefined);
  await close();
});

test('Run sends the chosen mutation', async () => {
  const { page, close } = await openAt('/graphql', { operations: `${viewer}\n${rename}`, variables: '{"login": "hubot"}' });
  await page.locator('#operation').selectOption({ label: 'mutation Rename' });
  await run(page);
  await answered(page, /^Status 200/);

  assert.deepEqual(JSON.parse(await response(page)), { data: { rename: { id: 'user-1', login: 'hubot' } } });
  const { query, operationName, variables } = JSON.parse(received()[0].body);
  assert.match(query, /^mutation Rename/);
  assert.deepEqual([operationName, variables], ['Rename', { login: 'hubot' }]);
  await close();
});

test('Run never moves to another operation by itself', async () => {
  const viewers = viewer.replace('Viewer', 'Viewers');
  const { page, close } = await openAt('/graphql', { operations: `${rename}\n${viewer}` });
  const select = page.locator('#operation');
  const selected = () => select.evaluate((element) => (element as HTMLSelectElement).selectedOptions[0]?.text);
  await select.selectOption({ label: 'query Viewer' });

  await type(page, 'Operations', `${rename}\n${viewer} {`);
  await page.locator('#status[data-state=error]').waitFor();
  await type(page, 'Operations', `${rename}\n${viewer}`);
  await page.locator('#status[data-state=ok]').waitFor();
  assert.equal(await selected(), 'query Viewer');

  await type(page, 'Operations', `${rename}\n${viewers}`);
  await run(page);
  await page.locator('#run-note', { hasText: 'Choose the operation to send.' }).waitFor();
  assert.equal(await selected(), undefined);
  assert.equal(await page.locator('#run').isDisabled(), true);
  assert.deepEqual(server.requests, []);

  await select.selectOption({ label: 'query Viewers' });
  await run(page);
  await answered(page, /^Status 200/);
  assert.equal(JSON.parse(received()[0].body).operationName, 'Viewers');
  await close();
});

test('only headers that are switched on are sent', async () => {
  const { page, close } = await openAt('/graphql');
  await addHeader(page, 'X-On', 'test-value');
  const off = await addHeader(page, 'X-Off', 'test-value');
  await off.getByLabel('Send').uncheck();
  const removed = await addHeader(page, 'X-Removed', 'test-value');
  await removed.getByRole('button', { name: 'Remove' }).click();
  await run(page);
  await answered(page, /^Status 200/);

  const { headers } = received()[0];
  assert.deepEqual([headers['x-on'], headers['x-off'], headers['x-removed']], ['test-value', undefined, undefined]);
  await close();
});

test('variables that are not a JSON object stop the request', async () => {
  const { page, close } = await openAt('/graphql');
  for (const [variables, message] of [['{"first": }', /not valid JSON/], ['[1]', /must be a JSON object/]] as const) {
    await type(page, 'Variables', variables);
    await run(page);
    await page.locator('#variables-note', { hasText: message }).waitFor();
  }
  assert.deepEqual(paths(), []);
  await close();
});

test('a double click sends one request, also while the code is still being generated', async () => {
  const { page, close } = await openAt('/graphql', { operations: rename, variables: '{"login": "hubot"}' });
  await type(page, 'Operations', rename.replace('Rename', 'Again'));
  await page.locator('#run').dblclick();
  await answered(page, /^Status 200/);
  assert.equal(JSON.parse(received()[0].body).operationName, 'Again');

  await page.locator('#load-schema').dblclick();
  await answer(page, 'Replace');
  await page.locator('#schema-note', { hasText: 'Schema loaded' }).waitFor();
  assert.equal(received().length, 2);
  await close();
});

test('a request goes to the address and with the headers of the moment of the click', async () => {
  const { page, close } = await openAt('/graphql');
  const row = await addHeader(page, 'X-Test', 'test-value');
  const header = await row.getByLabel('Header value', { exact: true }).elementHandle();
  await page.evaluate((header) => {
    document.getElementById('load-schema')!.click();
    for (const [input, text] of [[document.getElementById('endpoint'), '/half-typed'], [header, '-half-typed']] as const) {
      (input as HTMLInputElement).value += text;
      input!.dispatchEvent(new Event('input'));
    }
  }, header);
  await answer(page, 'Cancel');
  await page.locator('#schema-note', { hasText: 'The schema was not changed' }).waitFor();
  assert.deepEqual(received().map(({ path, headers }) => [path, headers['x-test']]), [['/graphql', 'test-value']]);
  await close();
});

test('a file that is still being read does not replace what came after it', async () => {
  const { page, close } = await openShared();
  const name = (index: number) => ({ name: `field${index}`, args: [], type: { kind: 'SCALAR', name: 'String' } });
  const file = { __schema: { queryType: { name: 'Query' }, types: [{ kind: 'OBJECT', name: 'Query', fields: Array.from({ length: 20_000 }, (_, i) => name(i)) }] } };
  await page.evaluate(([json, hash]) => {
    const files = new DataTransfer();
    files.items.add(new File([json], 'schema.json'));
    const picker = document.getElementById('file') as HTMLInputElement;
    picker.files = files.files;
    picker.dispatchEvent(new Event('change'));
    location.hash = hash;
  }, [JSON.stringify(file), await encodeShare({ schema, operations: viewer.replace('Viewer', 'Second'), fragments: '', options: defaultOptions })]);
  // The generator answers in order, so the file's answer is in before this one.
  await page.locator('#dart', { hasText: 'class Second' }).waitFor();
  assert.equal((await page.locator('#schema .cm-line').allTextContents()).join('\n'), schema);
  assert.equal(await page.locator('#ask').isVisible(), false);
  await close();
});

test('Reset ends a request that is still running', async () => {
  const { page, close } = await openAt('/slow');
  const failed = page.waitForEvent('requestfailed');
  await run(page);
  await answered(page, /Waiting/);
  await page.locator('#reset').click();
  await answer(page, 'Reset');
  await failed;
  await page.locator('#cancel').waitFor({ state: 'hidden' });
  assert.equal(await text(page, '#response-status'), 'No request sent yet.');
  await close();
});

test('an answer nested too deeply to lay out replaces the previous one', async () => {
  const { page, close } = await openAt('/graphql');
  await run(page);
  await answered(page, /^Status 200/);
  await page.locator('#endpoint').fill(`${server.origin}/deep`);
  await run(page);
  await answered(page, /39\.1 KB/);
  assert.match(await response(page), /^\{"data":\[{20}/);
  await close();
});

test('a subscription cannot be run', async () => {
  const { page, close } = await openAt('/graphql', {
    schema: `${schema}\ntype Subscription { renamed: User! }`,
    operations: 'subscription Renamed { renamed { login } }',
  });
  await page.locator('#run-note', { hasText: 'Subscriptions are not part of this version.' }).waitFor();
  assert.equal(await page.locator('#run').isDisabled(), true);
  await close();
});

// --- Answers that are not a success -------------------------------------------

const answers = [
  { path: '/errors', status: /^Status 200 OK · 1 GraphQL error · \d+ ms/, note: /^$/, shows: /"message": "Viewer is not available"/ },
  { path: '/http-error', status: /^Status 500 Internal Server Error · \d+ ms/, note: /is not JSON/, shows: /<h1>Not a GraphQL answer<\/h1>/ },
  { path: '/unauthorized', status: /^Status 401 Unauthorized · \d+ ms/, note: /^$/, shows: /"message": "Bad credentials"/ },
  { path: '/not-json', status: /^Status 200 OK · \d+ ms/, note: /is not JSON/, shows: /<h1>Not a GraphQL answer<\/h1>/ },
  { path: '/no-cors', status: /could not read an answer/, note: /does not allow requests from other websites \(CORS\).*allow the origin http:\/\/127\.0\.0\.1:\d+ /, shows: /^$/ },
  { path: '/broken', status: /stopped early/, note: /status 200, but the connection ended/, shows: /^$/ },
  { path: '/redirect', status: /sent a redirect/, note: /was not followed/, shows: /^$/ },
];
for (const { path, status, note, shows } of answers) {
  test(`Run explains the answer of ${path}`, async () => {
    const { page, recording, close } = await openAt(path);
    await run(page);
    await answered(page, status);
    assert.match(await text(page, '#response-note'), note);
    assert.match(await response(page), shows);
    await staysText(page, recording.violations);
    // The browser asks first on /no-cors, so the operation itself never leaves.
    assert.deepEqual(paths(), path === '/no-cors' ? [] : [path]);
    await close();
  });
}

for (const [path, signal] of [['/slow', 'request'], ['/slow-body', 'response']] as const) {
  test(`Cancel ends a request to ${path}, and the next one works`, async () => {
    const { page, close } = await openAt(path);
    const started = signal === 'request' ? page.waitForRequest(server.origin + path) : page.waitForResponse(server.origin + path);
    await run(page);
    await started;
    assert.equal(await page.locator('#run').isDisabled(), true);
    await page.locator('#cancel').click();
    await answered(page, /^Cancelled\.$/);
    assert.equal(await page.locator('#cancel').isVisible(), false);

    await page.locator('#endpoint').fill(`${server.origin}/graphql`);
    await run(page);
    await answered(page, /^Status 200/);
    await close();
  });
}

for (const [path, note] of [['/big', /^$/], ['/large', /larger than this page reads\. Only the first part is shown/]] as const) {
  test(`the page stays usable after the answer of ${path}`, async () => {
    const { page, close } = await openAt(path);
    await run(page);
    await answered(page, /^Status 200/);
    assert.match(await text(page, '#response-note'), note);

    await type(page, 'Operations', viewer.replace('Viewer', 'Another'));
    await page.locator('#operation option', { hasText: 'query Another' }).waitFor({ state: 'attached', timeout: 5_000 });
    await close();
  });
}

// --- Load schema ----------------------------------------------------------------

const schemaNote = (page: Page, expected: RegExp) => page.locator('#schema-note', { hasText: expected }).waitFor();

test('Load schema fills the editor and generates from it', async () => {
  const { page, close } = await openAt('/graphql', { schema: '', operations: 'query Viewer { viewer { login } }' });
  await page.locator('#status[data-state=error]').waitFor();
  await page.locator('#load-schema').click();
  await page.locator('#status[data-state=ok]').waitFor();

  await schemaNote(page, /^Schema loaded/);
  assert.match((await shown(page, 'Schema')).join('\n'), /type User \{\n {2}id: ID!\n {2}login: String!\n\}/);
  assert.deepEqual(received().map(({ body }) => JSON.parse(body).operationName), ['IntrospectionQuery']);
  await close();
});

test('Load schema asks before it replaces your own schema', async () => {
  const { page, close } = await openAt('/graphql');
  await page.locator('#load-schema').click();
  await answer(page, 'Cancel');
  await schemaNote(page, /was not changed/);
  await page.locator('#tab-schema').click();
  assert.equal((await shown(page, 'Schema')).join('\n'), schema);

  await page.locator('#load-schema').click();
  await answer(page, 'Replace');
  await schemaNote(page, /^Schema loaded/);
  assert.notEqual((await shown(page, 'Schema')).join('\n'), schema);
  await close();
});

const schemaFailures = [
  { path: '/no-introspection', says: /^This server does not share its schema.*open the \.graphql or introspection \.json file/ },
  { path: '/unauthorized', says: /^The server refused access.*Bad credentials/ },
  { path: '/not-json', says: /^The answer is not JSON/ },
  { path: '/no-cors', says: /\(CORS\).*open the \.graphql or introspection \.json file/ },
  { path: '/large', says: /^The schema is too large to load here/ },
];
for (const { path, says } of schemaFailures) {
  test(`Load schema explains the answer of ${path}`, async () => {
    const { page, close } = await openAt(path);
    await page.locator('#load-schema').click();
    await schemaNote(page, says);
    await page.locator('#tab-schema').click();
    assert.equal((await shown(page, 'Schema')).join('\n'), schema);
    await close();
  });
}

// --- Headers ----------------------------------------------------------------------

test('a sensitive header value is hidden until Show', async () => {
  const { page, close } = await openAt('/graphql');
  const row = await addHeader(page, 'Authorization', 'test-value');
  const value = row.getByLabel('Header value', { exact: true });
  assert.equal(await value.getAttribute('type'), 'password');
  await row.getByRole('button', { name: 'Show value of Authorization' }).click();
  assert.equal(await value.getAttribute('type'), 'text');
  await row.getByRole('button', { name: 'Hide value of Authorization' }).click();
  assert.equal(await value.getAttribute('type'), 'password');
  await close();
});

test('headers that a web page cannot set get a warning', async () => {
  const { page, close } = await openAt('/graphql');
  for (const name of ['Cookie', 'Host', 'Origin']) {
    const row = await addHeader(page, name, 'test-value');
    assert.match((await row.locator('.warning').textContent()) ?? '', new RegExp(`^Web pages cannot set ${name}\\.`));
  }
  await run(page);
  await answered(page, /^Status 200/);
  assert.doesNotMatch(JSON.stringify(received()[0].headers), /test-value/);
  await close();
});

test('headers are forgotten unless the visitor chooses to keep them', async () => {
  const { page, close } = await openAt('/graphql');
  const remember = page.locator('#remember');
  assert.equal(await remember.isChecked(), false);
  await addHeader(page, 'X-Secret-Name', 'test-value');
  await run(page);
  await answered(page, /^Status 200/);
  // The work itself is stored by now, the headers are not.
  assert.match(await storage(page), /dartpollo-playground:work/);
  assert.doesNotMatch(await storage(page), /X-Secret-Name|test-value/);
  await page.reload();
  await ready(page);
  assert.equal(await headerRows(page).count(), 0);

  await addHeader(page, 'X-Secret-Name', 'test-value');
  await remember.check();
  await page.reload();
  await ready(page);
  assert.equal(await remember.isChecked(), true);
  assert.equal(await headerRows(page).getByLabel('Header value', { exact: true }).inputValue(), 'test-value');

  await remember.uncheck();
  assert.doesNotMatch(await storage(page), /X-Secret-Name|test-value/);
  await page.reload();
  await ready(page);
  assert.equal(await headerRows(page).count(), 0);
  await close();
});

test('Reset removes everything the playground stored, and only that', async () => {
  const { page, close } = await openAt('/graphql');
  await page.evaluate(() => localStorage.setItem('another-site', 'kept'));
  await addHeader(page, 'Authorization', 'test-value');
  await page.locator('#remember').check();
  await page.locator('#reset').click();
  await answer(page, 'Reset');
  await headerRows(page).waitFor({ state: 'detached' });

  const keys = () => page.evaluate(() => Object.keys(localStorage));
  assert.deepEqual(await keys(), ['another-site']);
  assert.equal(await page.locator('#remember').isChecked(), false);
  await page.reload();
  await ready(page);
  assert.deepEqual(await keys(), ['another-site']);
  assert.equal(await headerRows(page).count(), 0);
  await close();
});

// --- An address the visitor did not type ----------------------------------------------

async function openLinkWithHeader() {
  const opened = await openShared({ endpoint: `${server.origin}/graphql` });
  await addHeader(opened.page, 'Authorization', 'test-value');
  return opened;
}

test('a shared address is shown, and gets no headers without a confirmation', async () => {
  const { page, close } = await openLinkWithHeader();
  assert.match(await text(page, '#notice'), new RegExp(`server address ${server.origin}/graphql\\. Nothing has been sent there`));

  await run(page);
  assert.match(await text(page, '#ask'), new RegExp(`${server.origin}/graphql came from a shared link.*Authorization`));
  assert.doesNotMatch(await text(page, '#ask'), /test-value/);
  await answer(page, 'Cancel');
  await page.locator('#ask').waitFor({ state: 'hidden' });
  await page.locator('#run:enabled').waitFor();
  assert.deepEqual(server.requests, []);

  await run(page);
  await answer(page, 'Send without headers');
  await answered(page, /^Status 200/);
  assert.equal(received()[0].headers.authorization, undefined);

  // Declining once does not count as a confirmation.
  await page.locator('#load-schema').click();
  await answer(page, 'Send without headers');
  await answer(page, 'Cancel');
  assert.equal(received()[1].headers.authorization, undefined);

  await run(page);
  const confirmed = page.waitForResponse(`${server.origin}/graphql`);
  await answer(page, 'Send headers');
  await confirmed;
  assert.deepEqual(received().map(({ headers }) => headers.authorization), [undefined, undefined, 'test-value']);
  await close();
});

test('a corrected shared address still needs the confirmation, also after a reload', async () => {
  const { page, close } = await openLinkWithHeader();
  const { port } = new URL(server.origin);
  for (const address of [`http://127.0.0.1:${port}/errors`, `https://127.0.0.1:${port}/graphql`, 'http://127.0.0.1:9/graphql']) {
    await page.locator('#endpoint').fill(address);
    await run(page);
    await answer(page, 'Cancel');
  }
  await page.reload();
  await ready(page);
  assert.equal(await page.locator('#endpoint').inputValue(), 'http://127.0.0.1:9/graphql');
  await addHeader(page, 'Authorization', 'test-value');
  await run(page);
  await answer(page, 'Cancel');
  assert.deepEqual(server.requests, []);
  await close();
});

test('retyping part of a shared address does not drop the question', async () => {
  const { page, close } = await openLinkWithHeader();
  const address = page.locator('#endpoint');
  // Each key changes the address, through forms that are no web address.
  for (const keys of [['x', 'Backspace'], ['Delete', 'h'], ['Delete', 'Delete', 'Delete', 'Delete', 'Delete', 'h', 't', 't', 'p', ':']]) {
    await address.focus();
    await address.evaluate((input) => (input as HTMLInputElement).setSelectionRange(0, 0));
    for (const key of keys) await page.keyboard.press(key);
    assert.equal(await address.inputValue(), `${server.origin}/graphql`);
    await run(page);
    await answer(page, 'Cancel');
    await page.locator('#load-schema:enabled').click();
    await answer(page, 'Cancel');
    await page.locator('#run:enabled').waitFor();
  }
  assert.deepEqual(server.requests, []);
  await close();
});

test('a long shared address cannot push its host out of the question', async () => {
  const path = `${'a'.repeat(1900)}/https://api.your-company.example/graphql`;
  const { page, close } = await openShared({ endpoint: `${server.origin}/${path}` });
  await page.setViewportSize({ width: 390, height: 600 });
  await addHeader(page, 'Authorization', 'test-value');
  await run(page);
  await page.locator('#ask[open]').waitFor();
  assert.match(await text(page, '#ask-text'), new RegExp(`They would go to ${server.origin}\\.$`));
  const hidden = await page.locator('#ask').evaluate((dialog) => dialog.scrollHeight - dialog.clientHeight);
  assert.ok(hidden <= 0, `${hidden} px of the question are out of view`);
  await close();
});

test('a confirmation counts only for the link it was given for', async () => {
  const other = await startGraphqlServer();
  try {
    const { page, close } = await openLinkWithHeader();
    await run(page);
    await page.locator('#ask[open]').waitFor();
    // A page that opened this one can put another link in its address at any time.
    const second = { schema, operations: viewer, fragments: '', options: defaultOptions, endpoint: `${other.origin}/graphql` };
    await page.evaluate((hash) => { location.hash = hash; }, await encodeShare(second));
    await page.locator('#notice', { hasText: other.origin }).waitFor();
    await answer(page, 'Send headers');

    await page.locator('#run:enabled').waitFor();
    await run(page);
    assert.match(await text(page, '#ask'), new RegExp(`${other.origin}/graphql came from a shared link`));
    await answer(page, 'Send without headers');
    await answered(page, /^Status 200/);
    assert.deepEqual(server.requests, []);
    assert.equal(other.requests.at(-1)?.headers.authorization, undefined);
    await close();
  } finally {
    await other.close();
  }
});

test('a second question waits and cannot answer the one about headers', async () => {
  const { page, close } = await openLinkWithHeader();
  await run(page);
  await page.locator('#ask[open]').waitFor();
  await page.locator('#file').setInputFiles({ name: 'own.graphql', mimeType: 'text/plain', buffer: Buffer.from('type Query { a: Int }') });
  // Opening is done once the picker is empty again, or while its question waits.
  await page.evaluate(() => new Promise((resolve) => setTimeout(resolve)));
  await answer(page, 'Send without headers');
  await answer(page, 'Replace');
  await answered(page, /^Status 200/);
  assert.equal(received()[0].headers.authorization, undefined);
  await page.locator('#schema .cm-line', { hasText: 'type Query { a: Int }' }).waitFor({ state: 'attached' });
  await close();
});

test('an address with look-alike letters is shown the way the browser reads it', async () => {
  // The first letter of "api" is Cyrillic.
  const { page, close } = await openShared({ endpoint: 'https://\u0430pi.example.invalid/graphql' });
  assert.match(await text(page, '#notice'), /https:\/\/xn--pi-\w+\.example\.invalid\/graphql/);
  assert.match(await page.locator('#endpoint').inputValue(), /^https:\/\/xn--/);
  await close();
});

test('a question starts on Cancel, so pressing Enter twice confirms nothing', async () => {
  const { page, close } = await openLinkWithHeader();
  await page.locator('#run').focus();
  await page.keyboard.press('Enter');
  await page.locator('#ask[open]').waitFor();
  assert.equal(await page.evaluate(() => document.activeElement?.textContent), 'Cancel');
  await page.keyboard.press('Enter');
  await answered(page, /Nothing was sent/);
  assert.deepEqual(server.requests, []);
  await close();
});

test('an address on another host is the visitor’s own', async () => {
  const { page, close } = await openLinkWithHeader();
  await page.locator('#endpoint').fill(`${server.origin.replace('127.0.0.1', 'localhost')}/graphql`);
  await run(page);
  await answered(page, /^Status 200/);
  assert.equal(received()[0].headers.authorization, 'test-value');
  await close();
});

test('a link cannot bring in an address that needs fixing first', async () => {
  const { page, close } = await openShared({ endpoint: 'htps://127.0.0.1/graphql' });
  assert.equal(await page.locator('#endpoint').inputValue(), '');
  await close();
});

test('the address of an example needs the confirmation too', async () => {
  const { page, recording, close } = await open();
  await page.locator('#example').selectOption('pokemon');
  await page.locator('#endpoint').and(page.locator(':not(:placeholder-shown)')).waitFor();
  await addHeader(page, 'Authorization', 'test-value');
  await page.locator('#run:enabled').waitFor();
  await run(page);
  await answer(page, 'Cancel');
  assert.deepEqual(strayRequests(recording, [site.url]), []);
  await close();
});

// --- Nothing leaves without a click ----------------------------------------------------

test('opening a link, typing and reloading send nothing', async () => {
  const { page, recording, close } = await openShared({ endpoint: `${server.origin}/graphql`, variables: '{"first": 1}' });
  await type(page, 'Operations', viewer.replace('Viewer', 'Typed'));
  await type(page, 'Variables', '{"first": 2}');
  await addHeader(page, 'X-Test', 'test-value');
  await page.locator('#endpoint').fill(`${server.origin}/errors`);
  await page.locator('#endpoint').blur();
  await page.locator('#operation option', { hasText: 'query Typed' }).waitFor({ state: 'attached' });
  await page.reload();
  await ready(page);
  assert.equal(await page.locator('#endpoint').inputValue(), `${server.origin}/errors`);
  assert.deepEqual(await shown(page, 'Variables'), ['{"first": 2}']);

  assert.deepEqual(server.requests, []);
  assert.deepEqual(strayRequests(recording, [site.url]), []);
  await close();
});

// --- Untrusted text from a server ---------------------------------------------------------

test('a tricky response is shown as text', async () => {
  const { page, recording, close } = await openAt('/tricky');
  await run(page);
  await answered(page, /^Status 200/);
  assert.equal(JSON.parse(await response(page)).data.viewer.login, trickyText);
  await staysText(page, recording.violations);
  await close();
});

test('a tricky error message is shown as text', async () => {
  const { page, recording, close } = await openAt('/tricky-error');
  await run(page);
  await answered(page, /1 GraphQL error/);
  await page.locator('#load-schema').click();
  await schemaNote(page, /<script>window\.hacked = true<\/script>/);
  await staysText(page, recording.violations);
  await close();
});

test('a tricky introspection result becomes a schema that still works', async () => {
  const { page, recording, close } = await openAt('/tricky', { schema: '', operations: 'query Viewer { viewer { login } }' });
  await page.locator('#load-schema').click();
  await page.locator('#status[data-state=ok]').waitFor();
  const sdl = (await shown(page, 'Schema')).join('\n');
  assert.match(sdl, /<script>window\.hacked = true<\/script>/);
  // The description tries to close itself and add a type.
  assert.doesNotMatch(sdl, /^\s*""" \} type Evil|[^\\]""" \} type Evil/m);
  await staysText(page, recording.violations);
  await close();
});

// --- The whole page -------------------------------------------------------------------------

test('using the whole page contacts only the site and the typed server', async () => {
  const { page, recording, close } = await open();
  const finished = () => page.locator('#status[data-state=ok]').waitFor();

  const examples = await page.locator('#example option:enabled').evaluateAll((all) => all.map((option) => (option as HTMLOptionElement).value));
  assert.ok(examples.length > 4);
  for (const example of examples) {
    await page.locator('#example').selectOption(example);
    await finished();
  }
  for (const tab of await page.getByRole('tab').all()) await tab.click();

  await page.locator('#tab-options').click();
  for (const input of await page.locator('input[type=checkbox][data-option]').all()) {
    await input.click();
    await input.click();
  }
  for (const scheme of ['simple', 'pathedWithFields', 'pathedWithTypes']) await page.locator('[data-option=namingScheme]').selectOption(scheme);
  await page.locator('[data-option=ignoreForFile]').fill('must_be_immutable');
  await page.locator('#add-scalar').click();
  await page.getByLabel('GraphQL scalar').last().fill('DateTime');
  await page.getByLabel('Dart type').last().fill('DateTime');
  await page.locator('[data-option=fileName]').fill('whole_page');
  await page.locator('#output-path', { hasText: 'whole_page.graphql.dart' }).waitFor({ state: 'attached' });
  await finished();

  await page.locator('#tab-dart').click();
  for (const id of ['exact', 'readable', 'copy-dart']) await page.locator(`#${id}`).click();
  const download = page.waitForEvent('download');
  await page.locator('#download').click();
  assert.equal((await download).suggestedFilename(), 'whole_page.graphql.dart');
  await page.locator('#tab-yaml').click();
  await page.locator('#copy-yaml').click();
  await page.locator('#toast', { hasText: 'build.yaml copied.' }).waitFor();

  const choose = page.waitForEvent('filechooser');
  await page.locator('#tab-schema').click();
  await page.locator('#open-file').click();
  await (await choose).setFiles({ name: 'schema.graphql', mimeType: 'text/plain', buffer: Buffer.from(schema) });
  await page.locator('#schema .cm-line', { hasText: 'type User { id: ID! login: String! }' }).waitFor();
  await page.locator('#tab-fragments').click();
  await type(page, 'Fragments', '');
  await page.locator('#tab-operations').click();
  await type(page, 'Operations', viewer);
  await type(page, 'Variables', '{"first": 1}');
  await page.locator('#status-text', { hasText: /^Generated/ }).waitFor();

  await page.locator('#endpoint').fill(`${server.origin}/graphql`);
  await addHeader(page, 'Authorization', 'test-value');
  await page.locator('#remember').check();
  await page.locator('#share').click();
  await page.locator('#share-variables').check();
  await page.locator('#share-endpoint').check();
  await page.locator('#share-copy').click();
  await page.locator('#share-copied', { hasText: 'Link copied.' }).waitFor();
  const link = await page.evaluate(() => navigator.clipboard.readText());
  await page.locator('#share-close').click();
  assert.deepEqual(server.requests, []);

  await run(page);
  await answered(page, /^Status 200/);
  await page.locator('#load-schema').click();
  await answer(page, 'Replace');
  await schemaNote(page, /^Schema loaded/);
  await page.locator('#endpoint').fill(`${server.origin}/slow`);
  const slow = page.waitForRequest(`${server.origin}/slow`);
  await type(page, 'Variables', '');
  await page.locator('#tab-operations').click();
  await type(page, 'Operations', 'query Again { viewer { login } }');
  await page.locator('#operation option', { hasText: 'query Again' }).waitFor({ state: 'attached' });
  await run(page);
  await slow;
  await page.locator('#cancel').click();
  await answered(page, /^Cancelled/);

  await page.reload();
  await ready(page);
  await page.evaluate((address) => (location.href = address), link);
  await page.getByRole('button', { name: 'Back to my work' }).click();
  await page.locator('#reset').click();
  await answer(page, 'Reset');
  await headerRows(page).waitFor({ state: 'detached' });
  await finished();

  assert.ok(recording.requests.some((url) => url.includes('/generator.')), 'the worker script is in the recording');
  assert.deepEqual(strayRequests(recording, [site.url, `${server.origin}/`]), []);
  assert.deepEqual(recording.violations, []);
  assert.deepEqual(recording.errors, []);
  assert.deepEqual(
    received().map(({ path, body }) => `${path} ${JSON.parse(body).operationName}`),
    ['/graphql Viewer', '/graphql IntrospectionQuery', '/slow Again'],
  );
  await close();
});

test('the recorder sees a stray request from the page and from its worker', async (t) => {
  const other = await startGraphqlServer();
  t.after(() => other.close());
  const { page, recording, close } = await open();
  await page.evaluate((url) => fetch(url).then((answer) => answer.text()), `${other.origin}/not-json?page`);
  await page.workers()[0].evaluate((url) => fetch(url).then((answer) => answer.text()), `${other.origin}/not-json?worker`);
  assert.deepEqual(strayRequests(recording, [site.url, `${server.origin}/`]), [`${other.origin}/not-json?page`, `${other.origin}/not-json?worker`]);
  await close();
});
