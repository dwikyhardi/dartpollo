import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { after, before, test } from 'node:test';
import { setTimeout as pause } from 'node:timers/promises';
import { fileURLToPath } from 'node:url';
import { isDeepStrictEqual } from 'node:util';
import { deflateRawSync, inflateRawSync } from 'node:zlib';
import type { Browser, Page } from 'playwright-core';
import { largeSchema } from '../../playground/test/large_schema.ts';
import { defaultOptions, projectFiles } from '../../src/playground/build-yaml.ts';
import type { GeneratorResult } from '../../src/playground/types.ts';
import { openPage, startBrowser, strayRequests, type Recording } from '../browser.ts';
import { startGraphqlServer, trickyText } from '../graphql-server.ts';
import { openPlayground, ready, shown, type, type OpenOptions } from '../playground.ts';
import { serveSite, type SiteServer } from '../site-server.ts';

const local = (path: string) => fileURLToPath(new URL(path, import.meta.url));

/** What the compiled generator gives in Node, which the Dart tests compare with the real builder. */
const generateInNode = (projects: { buildYaml: string; files: Record<string, string> }[]): GeneratorResult[] =>
  JSON.parse(execFileSync(
    process.execPath,
    [local('../../playground/test/js_runner.cjs'), local('../../src/playground/generated/generator.js')],
    { input: JSON.stringify(projects), maxBuffer: 1e9, encoding: 'utf8' },
  ));

interface Case { name: string; buildYaml: string; files: Record<string, string> }
/** The examples, and each option changed in each example, as the Dart tests use them. */
const cases: Case[] = JSON.parse(execFileSync(process.execPath, [local('../../playground/test/page_cases.ts')], { encoding: 'utf8' }));
const examples = cases.filter(({ name }) => name.startsWith('example '));
const find = (name: string) => cases.find((entry) => entry.name === name)!;

let browser: Browser;
let site: SiteServer;
before(async () => {
  [browser, site] = await Promise.all([startBrowser(), serveSite()]);
});
after(() => Promise.all([browser?.close(), site?.close()]));

type Opened = Awaited<ReturnType<typeof openPlayground>>;

/** A test on a fresh page. Whatever it does, nothing may leave the site or break the policy. */
function pageTest(name: string, run: (opened: Opened) => Promise<void>, options?: OpenOptions): void {
  test(name, async () => {
    const opened = await openPlayground(browser, site.url, options);
    try {
      await run(opened);
      checkRecording(opened.recording);
    } finally {
      await opened.close();
    }
  });
}

function checkRecording(recording: Recording): void {
  assert.deepEqual(strayRequests(recording, [site.url]), []);
  assert.deepEqual(recording.violations, []);
  assert.deepEqual(recording.errors, []);
}

/** Reads again until the value is right, because the page works after a pause in typing. */
async function eventually<T>(read: () => Promise<T>, expected: T): Promise<void> {
  const end = Date.now() + 20_000;
  let value = await read();
  while (!isDeepStrictEqual(value, expected) && Date.now() < end) {
    await pause(50);
    value = await read();
  }
  assert.deepEqual(value, expected);
}

async function copied(page: Page, button = '#copy-dart'): Promise<string> {
  await page.evaluate(() => navigator.clipboard.writeText(''));
  await page.locator(button).click();
  await page.waitForFunction(async () => (await navigator.clipboard.readText()) !== '');
  return page.evaluate(() => navigator.clipboard.readText());
}

/** Pastes as a person does. Typing goes through the browser's own editing, which takes minutes for long texts. */
async function paste(page: Page, editor: string, text: string): Promise<void> {
  await page.getByRole('textbox', { name: editor, exact: true }).click();
  await page.keyboard.press('ControlOrMeta+a');
  await page.evaluate((text) => navigator.clipboard.writeText(text), text);
  await page.keyboard.press('ControlOrMeta+v');
}

const text = (page: Page, selector: string) => page.locator(selector).textContent();
const waitForText = (page: Page, selector: string, part: string) => page.locator(selector).filter({ hasText: part }).waitFor();
const generated = (page: Page) => page.locator('#status[data-state=ok]').waitFor();
const failed = (page: Page, message: string) => page.locator('#status[data-state=error]').filter({ hasText: message }).waitFor();
const storage = (page: Page) => page.evaluate(() => ({ ...localStorage }) as Record<string, string>);
/** Waits until the browser keeps `part`, so that a reload or a link comes after it. */
const stored = (page: Page, part: string) =>
  page.waitForFunction((part) => Object.values(localStorage).some((value) => value.includes(part)), part);
const chooseFile = (page: Page, name: string, content: string) =>
  page.setInputFiles('#file', { name, mimeType: 'text/plain', buffer: Buffer.from(content) });

/** Opens a schema file from another tab. The page then shows the Schema tab. */
async function openSchema(page: Page, content: string, name = 'schema.graphql'): Promise<void> {
  await chooseFile(page, name, content);
  await page.locator('#tab-schema[aria-selected=true]').waitFor();
}

async function notHacked(page: Page): Promise<void> {
  assert.equal(await page.evaluate(() => (window as { hacked?: unknown }).hacked), undefined);
  // The policy stops such code too, so also check that no element was made from the text.
  assert.equal(await page.locator('#playground :is(img[src], script, iframe, [onerror])').count(), 0);
}

// --- The generator in the browser ---------------------------------------------

pageTest('every example gives exactly what the generator gives in Node', async ({ page }) => {
  const results = generateInNode(examples);
  for (const [index, { name, buildYaml }] of examples.entries()) {
    await page.selectOption('#example', name.replace('example ', ''));
    await eventually(() => text(page, '#output-path'), results[index].outputs[0].path);
    assert.equal(await page.locator('#status').getAttribute('data-state'), 'ok', name);
    assert.equal(await copied(page), results[index].outputs[0].content, name);
    await page.click('#tab-yaml');
    assert.equal(await copied(page, '#copy-yaml'), buildYaml, name);
    assert.equal((await shown(page, 'build.yaml')).join('\n'), buildYaml, name);
    await page.click('#tab-dart');
  }
});

pageTest('Readable changes only what is shown, and Download gives the exact file', async ({ page }) => {
  const [{ outputs: [output] }] = generateInNode([find('example viewer')]);
  assert.notEqual(output.readable, output.content);
  assert.equal((await shown(page, 'Generated Dart')).join('\n'), output.readable);
  const [download] = await Promise.all([page.waitForEvent('download'), page.click('#download')]);
  assert.equal(download.suggestedFilename(), 'viewer.graphql.dart');
  assert.equal(readFileSync(await download.path(), 'utf8'), output.content);

  await page.click('#exact');
  assert.equal(await page.getAttribute('#exact', 'aria-pressed'), 'true');
  await eventually(async () => (await shown(page, 'Generated Dart')).join('\n'), output.content);
  await page.click('#readable');
  await eventually(async () => (await shown(page, 'Generated Dart')).join('\n'), output.readable);
});

pageTest('the page says where the .g.dart file comes from and which commands to run', async ({ page }) => {
  assert.match((await text(page, '.part-note'))!, /viewer\.graphql\.g\.dart part comes from json_serializable and is not produced here/);
  await page.click('#tab-project');
  const project = await page.locator('#panel-project').innerText();
  for (const part of ['dart pub add equatable', 'dart run build_runner build', 'lib/graphql/viewer.graphql', 'json_serializable']) {
    assert.ok(project.includes(part), part);
  }
});

// --- Options ------------------------------------------------------------------

const option = (page: Page, key: string) => page.locator(`[data-option=${key}]`);
const changes: [string, (page: Page) => Promise<unknown>][] = [
  ['generate_helpers', (page) => option(page, 'generateHelpers').check()],
  ['generate_queries off', (page) => option(page, 'generateQueries').uncheck()],
  ['optimize_document_nodes', async (page) => {
    await option(page, 'generateHelpers').check();
    await option(page, 'optimizeDocumentNodes').check();
  }],
  ['convert_enum_to_string', (page) => option(page, 'convertEnumToString').check()],
  ['append_type_name', (page) => option(page, 'appendTypeName').check()],
  ['type_name_field', async (page) => {
    await option(page, 'appendTypeName').check();
    await option(page, 'typeNameField').fill('id');
  }],
  ['naming_scheme pathedWithFields', (page) => option(page, 'namingScheme').selectOption('pathedWithFields')],
  ['naming_scheme simple', (page) => option(page, 'namingScheme').selectOption('simple')],
  ['ignore_for_file', (page) => option(page, 'ignoreForFile').fill('unused_import, must_be_immutable')],
  ['scalar_mapping with imports', async (page) => {
    await page.click('#add-scalar');
    await page.getByLabel('GraphQL scalar').fill('AccountId');
    await page.getByLabel('Dart type').fill('Id');
    await page.getByLabel('Imports for the type').fill('package:a/a.dart, package:b/b.dart');
  }],
];

test('each option control changes build.yaml and the generated code', async (context) => {
  // This example has an enum, an input, a fragment and nested classes, but no custom scalar.
  const [base, ...results] = generateInNode([find('example mutation'), ...changes.map(([name]) => find(`mutation: ${name}`))]);
  for (const [index, [name, change]] of changes.entries()) {
    await context.test(name, async () => {
      const { page, recording, close } = await openPlayground(browser, site.url);
      await page.selectOption('#example', 'mutation');
      await page.click('#tab-options');
      await change(page);
      await page.click('#tab-yaml');
      await eventually(() => copied(page, '#copy-yaml'), find(`mutation: ${name}`).buildYaml);
      await page.click('#tab-dart');
      const { content } = results[index].outputs[0];
      await eventually(() => copied(page), content);
      if (name !== 'type_name_field') assert.notEqual(content, base.outputs[0].content);
      checkRecording(recording);
      await close();
    });
  }
});

pageTest('the file name names the generated file, and an unusable one falls back', async ({ page }) => {
  await page.click('#tab-options');
  await option(page, 'fileName').fill('my_query');
  await eventually(() => text(page, '#output-path'), 'lib/__generated__/my_query.graphql.dart');
  await option(page, 'fileName').fill('../escape');
  await eventually(() => text(page, '#output-path'), 'lib/__generated__/operations.graphql.dart');
  assert.equal(await option(page, 'fileName').getAttribute('aria-invalid'), 'true');
});

pageTest('an unknown scalar can be mapped to String with one click', async ({ page }) => {
  await type(page, 'Operations', 'query Q { viewer { accountId } }');
  await failed(page, 'AccountId');
  await page.getByRole('button', { name: 'Map AccountId to String' }).click();
  await generated(page);
  assert.equal(await page.getByLabel('GraphQL scalar').inputValue(), 'AccountId');
  assert.match(await copied(page), /late String accountId/);
  await page.locator('#scalars').getByRole('button', { name: 'Remove' }).click();
  await failed(page, 'AccountId');
});

// --- Errors -------------------------------------------------------------------

const mistakes = [
  { editor: 'Schema', bad: 'type Query {\n  viewer: }', place: 'line 2, column 11', at: '  viewer: ^}', good: 'type Query { viewer: User! }\ntype User { id: ID! login: String! }' },
  { editor: 'Operations', bad: 'query A {\n  viewer {\n    nope\n  }\n}', place: 'line 3, column 5', at: '    ^nope', good: '{ viewer { id } }' },
  { editor: 'Fragments', bad: 'fragment F on User {\n  id\n  nope\n}', place: 'line 3, column 3', at: '  ^nope', good: 'fragment F on User { id }' },
];
for (const { editor, bad, place, at, good } of mistakes) {
  pageTest(`a mistake under ${editor} is shown at its place, and fixing it works`, async ({ page }) => {
    const tab = page.locator(`#tab-${editor.toLowerCase()}`);
    const before = await copied(page);
    if (editor === 'Fragments') await type(page, 'Operations', 'query Q { viewer { ...F } }');
    await tab.click();
    await type(page, editor, bad);
    await failed(page, `${editor}, ${place}: `);
    assert.equal(await page.locator(`#${editor.toLowerCase()} .cm-lintRange-error, #${editor.toLowerCase()} .cm-lintPoint-error`).count(), 1);
    assert.match((await tab.textContent())!, /has a problem/);
    assert.equal(await page.locator('#input-tabs .mark').count(), 1);

    assert.ok(await page.locator('#outdated').isVisible());
    if (editor !== 'Fragments') assert.equal(await copied(page), before);

    await page.click('#tab-options');
    await page.getByRole('button', { name: 'Go to the problem' }).click();
    await page.keyboard.insertText('^');
    assert.ok((await shown(page, editor)).includes(at), (await shown(page, editor)).join('\n'));

    await type(page, editor, good);
    await generated(page);
    assert.equal(await page.locator('#outdated').isVisible(), false);
    assert.equal(await page.locator('.cm-lint-marker-error, #input-tabs .mark').count(), 0);
  });
}

// --- Never freezes ------------------------------------------------------------

/** Runs `action` and gives the longest time in which the page could not react. */
async function longestFreeze(page: Page, action: () => Promise<unknown>): Promise<number> {
  await page.evaluate(() => {
    const watch = { longest: 0, last: performance.now() };
    Object.assign(window, { watch });
    setInterval(() => {
      watch.longest = Math.max(watch.longest, performance.now() - watch.last);
      watch.last = performance.now();
    }, 10);
  });
  await action();
  return page.evaluate(() => (window as unknown as { watch: { longest: number } }).watch.longest);
}

const manyOperations = Array.from({ length: 300 }, (_, i) => `query Q${i} { node0 { id next { id } } }`).join('\n');
const smallSchema = 'type Query { viewer: User! } type User { id: ID! friend: User }';
const doublingFragments = `{ viewer { ...F0 } }\n${Array.from({ length: 26 }, (_, i) =>
  `fragment F${i} on User { id ${i < 25 ? `...F${i + 1} friend { ...F${i + 1} }` : ''} }`).join('\n')}`;

// The large request is left unanswered by the test, because how long the generator
// takes for it depends on the generator. The doubling fragments are slow by nature.
const slowInputs: [string, (page: Page) => Promise<unknown>, (page: Page) => Promise<unknown>, string?][] = [
  ['hundreds of operations on a very large schema, left unanswered,', async (page) => {
    await paste(page, 'Operations', manyOperations);
    await failed(page, 'Operations, line 1');
  }, (page) => openSchema(page, largeSchema(1500)), 'Type1499'],
  ['fragments that double 25 times', (page) => openSchema(page, smallSchema), async (page) => {
    await page.click('#tab-operations');
    await paste(page, 'Operations', doublingFragments);
  }],
];
for (const [name, prepare, start, unanswered] of slowInputs) {
  pageTest(`${name} stop at the time limit while the page keeps working`, async ({ page }) => {
    await prepare(page);
    const freeze = await longestFreeze(page, async () => {
      await start(page);
      await failed(page, 'Stopped after 2 seconds');
    });
    assert.ok(freeze < 1000, `the page did not react for ${freeze} ms`);

    await page.click('#tab-options');
    await chooseFile(page, 'schema.graphql', smallSchema);
    await page.locator('#ask').getByRole('button', { name: 'Replace' }).click();
    await page.locator('#tab-schema[aria-selected=true]').waitFor();
    await page.click('#tab-operations');
    await type(page, 'Operations', 'query Again { viewer { id } }');
    await generated(page);
    assert.match(await copied(page), /class Again/);
  }, { timeLimit: 2000, unanswered });
}

pageTest('a very large schema generates within the normal limit, with the same code as in Node', async ({ page }) => {
  const schema = largeSchema(1500);
  const operations = 'query Big { node0 { id next { id } } }';
  const [{ outputs: [output] }] = generateInNode([projectFiles({ schema, operations, fragments: '', options: { ...defaultOptions, fileName: 'viewer', generateHelpers: false, ignoreForFile: 'must_be_immutable' } })]);
  await type(page, 'Operations', operations);
  await failed(page, 'Operations, line 1');
  const freeze = await longestFreeze(page, async () => {
    await openSchema(page, schema);
    await generated(page);
  });
  assert.equal(await copied(page), output.content);
  assert.ok(freeze < 1000, `the page did not react for ${freeze} ms`);
});

for (const [name, operations] of [
  ['garbage', '\u0000{]"$%\n'.repeat(100_000)],
  ['selections nested 100,000 deep', '{a'.repeat(100_000)],
  ['one word of 200,000 letters', 'x'.repeat(200_000)],
]) {
  pageTest(`${name} gives an error without a freeze`, async ({ page }) => {
    const freeze = await longestFreeze(page, async () => {
      await paste(page, 'Operations', operations);
      await page.locator('#status[data-state=error]').waitFor();
    });
    const { length } = (await text(page, '#status-text'))!;
    assert.ok(length < 2000, `a message of ${length} characters`);
    assert.ok(freeze < 1000, `the page did not react for ${freeze} ms`);
    await type(page, 'Operations', '{ viewer { id } }');
    await generated(page);
  });
}

test('without a loaded generator there is no code to copy, and the reason is shown', async () => {
  const { page } = await openPage(browser);
  let refuse = () => {};
  await page.route('**/generator*.js', async (route) => {
    await new Promise<void>((resolve) => { refuse = resolve; });
    await route.abort();
  });
  const asked = page.waitForRequest('**/generator*.js');
  await page.goto(`${site.url}playground/`);
  await asked;
  try {
    for (const button of ['#copy-dart', '#download']) assert.ok(await page.isDisabled(button), `${button} while loading`);
  } finally {
    refuse();
  }
  await failed(page, 'could not be loaded');
  for (const button of ['#copy-dart', '#download']) assert.ok(await page.isDisabled(button), `${button} after it failed`);
  await page.context().close();
});

// --- Share links --------------------------------------------------------------

const link = (content: unknown) => `v1=${deflateRawSync(JSON.stringify(content)).toString('base64url')}`;
const unpack = (address: string) => inflateRawSync(Buffer.from(address.split('#v1=')[1], 'base64url')).toString();
const shared = { schema: smallSchema, operations: 'query FromLink { viewer { id } }' };

/** The link the Share dialog gives, with the named boxes ticked. */
async function shareLink(page: Page, ...ticked: ('variables' | 'endpoint')[]): Promise<string> {
  const field = page.locator('#share-link');
  // Otherwise the link from the previous time could be read as the new one.
  await field.evaluate((input) => { (input as HTMLInputElement).value = ''; });
  await page.click('#share');
  await eventually(async () => (await field.inputValue()).includes('#v1='), true);
  for (const box of ticked) {
    const before = await field.inputValue();
    await page.check(`#share-${box}`);
    await eventually(async () => !['', before].includes(await field.inputValue()), true);
  }
  const address = await field.inputValue();
  await page.click('#share-close');
  return address;
}

/** Fills in every part of a version that differs from the examples. */
async function fillIn(page: Page): Promise<void> {
  await type(page, 'Operations', 'query Mine { viewer { ...F accountId } }');
  await page.click('#tab-fragments');
  await type(page, 'Fragments', 'fragment F on User { id } # é 日本語');
  await page.click('#tab-options');
  await option(page, 'fileName').fill('mine');
  await option(page, 'convertEnumToString').check();
  await page.click('#add-scalar');
  await page.getByLabel('GraphQL scalar').fill('AccountId');
  await page.getByLabel('Dart type').fill('int');
  await type(page, 'Variables', '{"mine": "variable-text"}');
  await page.fill('#endpoint', 'http://127.0.0.1:9/mine');
}

pageTest('a share link brings back the files and options, and the rest only when ticked', async ({ page }) => {
  await fillIn(page);
  const plain = await shareLink(page);
  const full = await shareLink(page, 'variables', 'endpoint');
  for (const part of ['variable-text', '127.0.0.1:9', 'variables', 'endpoint']) {
    assert.ok(!unpack(plain).includes(part), part);
    assert.ok(unpack(full).includes(part), part);
  }

  const other = await openPlayground(browser, site.url, { hash: plain.split('#')[1] });
  await generated(other.page);
  assert.equal(await other.page.inputValue('#endpoint'), '');
  assert.match(await copied(other.page), /late int accountId/);
  // The same link again means that every file and option is the same.
  assert.equal(await shareLink(other.page), plain);
  await other.close();

  const whole = await openPlayground(browser, site.url, { hash: full.split('#')[1] });
  assert.equal(await shareLink(whole.page, 'variables', 'endpoint'), full);
  await whole.close();
});

pageTest('a share link never holds header names or values', async ({ page }) => {
  await fillIn(page);
  await page.click('#add-header');
  await page.getByLabel('Header name').fill('X-Fake-Name');
  await page.getByLabel('Header value').fill('fake-header-text');
  await page.check('#remember');
  await stored(page, 'fake-header-text');
  for (const address of [await shareLink(page), await shareLink(page, 'variables', 'endpoint')]) {
    const content = unpack(address);
    for (const word of ['X-Fake-Name', 'fake-header-text', 'eader']) {
      assert.ok(!address.includes(word) && !content.includes(word), word);
      assert.ok(!address.includes(Buffer.from(word).toString('base64url')), word);
    }
    const allowed = ['schema', 'operations', 'fragments', 'options', 'variables', 'endpoint'];
    assert.deepEqual(Object.keys(JSON.parse(content)).filter((key) => !allowed.includes(key)), []);
  }
});

pageTest('a version that is too large for a link is refused with a reason', async ({ page }) => {
  const noise = Array.from({ length: 4000 }, (_, i) => Math.sin(i + 1)).join(' ');
  await type(page, 'Operations', `{ viewer { id } } # ${noise}`);
  await page.click('#share');
  await waitForText(page, '#share-warning', 'This version is too large for a link. Shorten the schema');
  assert.equal(await page.inputValue('#share-link'), '');
  assert.ok(await page.isDisabled('#share-copy'));
});

pageTest('a link that cannot be read is explained and leaves the saved work alone', async ({ page, recording }) => {
  await type(page, 'Operations', 'query Own { viewer { id } }');
  await stored(page, 'query Own');
  const work = await storage(page);
  for (const [hash, message] of [
    [link(shared).slice(0, -8), 'This link is damaged or incomplete.'],
    ['v2=abc', 'This link was made by another version'],
  ]) {
    for (const open of [
      async () => {
        const next = await page.context().newPage();
        await next.goto(`${site.url}playground/#${hash}`);
        return next;
      },
      async () => {
        await page.evaluate((hash) => { location.hash = hash; }, hash);
        return page;
      },
    ]) {
      const opened = await open();
      await waitForText(opened, '#notice-text', message);
      await ready(opened);
      assert.equal(new URL(opened.url()).hash, '');
      assert.deepEqual(await shown(opened, 'Operations'), ['query Own { viewer { id } }']);
      assert.deepEqual(await storage(opened), work);
      await opened.locator('#notice').getByRole('button', { name: 'Close' }).click();
      assert.equal(await opened.evaluate(() => document.activeElement?.id), 'example');
      if (opened !== page) await opened.close();
    }
  }
  checkRecording(recording);
});

pageTest('a damaged link after a shared one keeps the choice about your own work', async ({ page }) => {
  await type(page, 'Operations', 'query Own { viewer { id } }');
  await stored(page, 'query Own');
  await page.evaluate((hash) => { location.hash = hash; }, link(shared));
  await waitForText(page, '#notice-text', 'This version came from a shared link.');
  await page.evaluate(() => { location.hash = 'v1=damaged'; });
  await waitForText(page, '#notice-text', 'This link is damaged or incomplete.');
  await page.getByRole('button', { name: 'Back to my work' }).click();
  assert.deepEqual(await shown(page, 'Operations'), ['query Own { viewer { id } }']);
  await type(page, 'Operations', 'query Later { viewer { id } }');
  await stored(page, 'query Later');
});

pageTest('unticking a box while a large link is made leaves that part out', async ({ page }) => {
  // As a file would: typing this much takes the simulated keyboard minutes.
  const large = { ...shared, operations: '{ viewer { id } }', variables: JSON.stringify({ large: 'a'.repeat(3_000_000) }) };
  await page.evaluate((hash) => { location.hash = hash; }, link(large));
  await waitForText(page, '#notice-text', 'This version came from a shared link.');
  await page.click('#share');
  await page.evaluate(async (text) => {
    const box = document.getElementById('share-variables')!;
    box.click();
    box.click();
    // Takes at least as long as the link with the variables.
    const pack = () => new Response(new Blob([text]).stream().pipeThrough(new CompressionStream('deflate-raw'))).arrayBuffer();
    await pack();
    await pack();
  }, JSON.stringify(large));
  await eventually(async () => (await page.inputValue('#share-link')).includes('#v1='), true);
  assert.ok(!unpack(await page.inputValue('#share-link')).includes('large'));
});

pageTest('going back while a shared version is generated leaves none of its code', async ({ page }) => {
  await type(page, 'Operations', 'query Own { viewer { nope } }');
  await stored(page, 'query Own');

  const next = await page.context().newPage();
  await next.route(/\/_astro\/generator\.[\w-]+\.js$/, async (route) => {
    await pause(1500);
    await route.continue();
  });
  await next.goto(`${site.url}playground/#${link(shared)}`);
  await next.getByRole('button', { name: 'Back to my work' }).click();
  assert.equal(await next.locator('#playground[data-ready]').count(), 0);
  await ready(next);

  await next.locator('#status[data-state=error]').waitFor();
  assert.deepEqual(await shown(next, 'Operations'), ['query Own { viewer { nope } }']);
  assert.equal((await shown(next, 'Generated Dart')).join(''), '');
  assert.equal(await next.locator('#outdated').isVisible(), false);
  assert.equal(await next.locator('#copy-dart').isDisabled(), true);
});

test('opening a share link sends nothing to the address in it', async (context) => {
  const server = await startGraphqlServer();
  context.after(() => server.close());
  const endpoint = `${server.origin}/graphql`;
  const { page, recording, close } = await openPlayground(browser, site.url, {
    hash: link({ ...shared, endpoint, variables: '{"a":1}' }),
  });
  await generated(page);
  await waitForText(page, '#notice-text', `It includes the server address ${endpoint}. Nothing has been sent there.`);
  assert.equal(await page.inputValue('#endpoint'), endpoint);
  assert.equal(page.url(), `${site.url}playground/`);
  await stored(page, 'query FromLink');
  assert.match(await copied(page), /class FromLink/);
  checkRecording(recording);
  assert.deepEqual(server.requests, []);
  await close();
});

pageTest('headers and other extra fields in a link change nothing', async ({ page }) => {
  await page.click('#add-header');
  await page.getByLabel('Header name').fill('X-Own');
  await page.getByLabel('Header value').fill('own-text');
  await page.check('#remember');
  await stored(page, 'own-text');
  const own = (await storage(page))['dartpollo-playground:headers'];
  const evil = [{ name: 'X-Evil', value: 'evil-text', enabled: true }];
  const hash = link({ ...shared, headers: evil, remember: true, linkHost: 'https://elsewhere.invalid', options: { headers: evil } });
  await page.evaluate((hash) => { location.hash = hash; }, hash);
  await waitForText(page, '#notice-text', 'This version came from a shared link.');
  assert.deepEqual(await page.getByLabel('Header name').evaluateAll((inputs) => inputs.map((input) => (input as HTMLInputElement).value)), ['X-Own']);
  const kept = await storage(page);
  assert.equal(kept['dartpollo-playground:headers'], own);
  assert.ok(!JSON.stringify(kept).includes('vil') && !JSON.stringify(kept).includes('elsewhere'));
});

for (const choice of ['Keep this version', 'Back to my work']) {
  pageTest(`with own work, a shared link waits for a choice: ${choice}`, async ({ page }) => {
    await type(page, 'Operations', 'query Own { viewer { id } }');
    await stored(page, 'query Own');
    const work = await storage(page);

    const next = await page.context().newPage();
    await next.goto(`${site.url}playground/#${link(shared)}`);
    await waitForText(next, '#notice-text', 'Your own work is still saved.');
    await ready(next);
    await type(next, 'Operations', 'query Edited { viewer { id } }');
    await eventually(async () => (await copied(next)).includes('class Edited'), true);
    assert.deepEqual(await storage(next), work);

    await next.getByRole('button', { name: choice }).click();
    assert.equal(await next.locator('#notice').isVisible(), false);
    const expected = choice === 'Keep this version' ? 'query Edited { viewer { id } }' : 'query Own { viewer { id } }';
    await stored(next, expected);
    await next.reload();
    await ready(next);
    assert.deepEqual(await shown(next, 'Operations'), [expected]);
  });
}

test('an address in a link that is not a web address is dropped', async (context) => {
  for (const endpoint of ['htps://example.invalid/graphql', 'javascript:window.hacked=true', 'data:text/html,hi', '//example.invalid', 'example.invalid']) {
    await context.test(endpoint, async () => {
      const { page, recording, close } = await openPlayground(browser, site.url, { hash: link({ ...shared, endpoint }) });
      assert.equal(await page.inputValue('#endpoint'), '');
      assert.deepEqual(await page.locator('#notice-text p').allTextContents(), ['This version came from a shared link.']);
      await notHacked(page);
      checkRecording(recording);
      await close();
    });
  }
});

// --- Text that tries to run as code -------------------------------------------

const version = (name: string) =>
  /^version:\s*(\S+)/m.exec(readFileSync(local(`../../../packages/${name}/pubspec.yaml`), 'utf8'))![1];

pageTest('the install command names the versions of this checkout', async ({ page }) => {
  await page.click('#tab-options');
  await page.locator('input[data-option=generateHelpers]').check();
  await page.click('#tab-project');
  const command = `dart pub add dartpollo:${version('dartpollo')} equatable gql json_annotation ` +
    `dev:build_runner dev:dartpollo_generator:${version('dartpollo_generator')} dev:json_serializable`;
  await eventually(() => text(page, '#pub-add'), command);
});

const pwned = 'void pwned() {}';
/** Option values that would put code into the generated file. */
const hostileOptions = {
  ignoreForFile: `must_be_immutable\n${pwned}`,
  scalars: [{ graphqlType: 'Stamp', dartType: `DateTime x; ${pwned} DateTime`, imports: '', parserImport: '' }],
};

pageTest('option values from a link that could become code are reset, and the page says why', async ({ page }) => {
  await waitForText(page, '#notice-text', 'ignore_for_file was reset, because "must_be_immutable\\nvoid pwned() {}" is not a list of lint names.');
  await waitForText(page, '#notice-text', 'dart_type of scalar_mapping 1 was reset');
  await generated(page);
  assert.ok(!(await copied(page)).includes('pwned'));
}, { hash: link({ ...shared, options: hostileOptions }) });

pageTest('saved option values that could become code are reset, and the page says why', async ({ page }) => {
  await page.evaluate((work) => localStorage.setItem('dartpollo-playground:work', JSON.stringify(work)), { ...shared, options: hostileOptions });
  await page.reload();
  await ready(page);
  await waitForText(page, '#notice-text', 'Some saved options were not restored.');
  await waitForText(page, '#notice-text', 'ignore_for_file was reset');
  await generated(page);
  const code = await copied(page);
  assert.match(code, /class FromLink/);
  assert.ok(!code.includes('pwned'));
});

test('tricky text in every part of a share link stays text', async () => {
  const scalar = { graphqlType: trickyText, dartType: trickyText, imports: trickyText, parserImport: trickyText };
  const endpoint = `https://example.invalid/${trickyText}`;
  const { page, recording, close } = await openPlayground(browser, site.url, {
    hash: link({
      schema: trickyText,
      operations: trickyText,
      fragments: trickyText,
      variables: trickyText,
      endpoint,
      options: { fileName: trickyText, typeNameField: trickyText, ignoreForFile: trickyText, scalars: [scalar] },
    }),
  });
  // The address is shown the way the browser reads it.
  await waitForText(page, '#notice-text', '%3Cimg%20src=x%20onerror=');
  await failed(page, '');
  for (const tab of ['schema', 'operations', 'fragments', 'options', 'yaml', 'project']) await page.click(`#tab-${tab}`);
  await notHacked(page);
  checkRecording(recording);
  await close();
});

pageTest('tricky text in a schema description and in an error stays text', async ({ page }) => {
  const description = trickyText.replaceAll('"""', '\\"""');
  await page.click('#tab-schema');
  await type(page, 'Schema', `"""${description}"""\ntype Query {\n  "${'<img src=x onerror=window.hacked=1>'}"\n  viewer: String! }`);
  await page.click('#tab-operations');
  await type(page, 'Operations', 'query Q { viewer }');
  await eventually(async () => (await copied(page)).includes('class Q'), true);
  await notHacked(page);

  await type(page, 'Operations', `query Q { viewer(a: "${'<img src=x onerror=window.hacked=1>'}") <img src=x onerror=window.hacked=1> }`);
  await failed(page, 'Operations, line 1');
  await page.locator('#operations .cm-lint-marker-error').hover();
  await page.locator('.cm-tooltip').waitFor();
  await notHacked(page);
});

test('a tricky opened file and file name stay text', async (context) => {
  const server = await startGraphqlServer();
  context.after(() => server.close());
  const answer = await fetch(`${server.origin}/tricky`, { method: 'POST', body: JSON.stringify({ query: '{ __schema { x } }' }) });
  const introspection = await answer.text();
  const name = '<img src=x onerror=window.hacked=1>';
  for (const [file, content, part] of [
    [`${name}.graphql`, `# ${trickyText}`, '# </script>'],
    [`${name}.json`, introspection, '</script><script>'],
  ]) {
    const { page, recording, close } = await openPlayground(browser, site.url);
    await openSchema(page, content, file);
    await waitForText(page, '#announcer', `${file} opened.`);
    const lines = await shown(page, 'Schema');
    assert.ok(lines.some((line) => line.includes(part)), lines.join('\n'));
    if (file.endsWith('.json')) {
      // A description must not be able to end early and add a type of its own.
      assert.deepEqual(lines.filter((line) => /^(type|scalar) /.test(line)), ['type Query {', 'type Mutation {', 'type User {']);
      await page.click('#tab-operations');
      await type(page, 'Operations', 'query Q { viewer { login } }');
      await eventually(async () => (await copied(page)).includes('class Q'), true);
    }
    await notHacked(page);
    checkRecording(recording);
    await close();
  }
});

pageTest('a file that is not a schema is explained and changes nothing', async ({ page }) => {
  await page.click('#tab-schema');
  const before = await shown(page, 'Schema');
  await chooseFile(page, 'other.json', '{"a": 1}');
  await waitForText(page, '#file-problem', 'This JSON file is not a GraphQL introspection result.');
  assert.deepEqual(await shown(page, 'Schema'), before);
});

// --- Work between visits ------------------------------------------------------

pageTest('work is kept between visits, also when the page closes right after typing', async ({ page }) => {
  await fillIn(page);
  const before = await shareLink(page, 'variables');
  await page.fill('#endpoint', 'http://127.0.0.1:9/last');
  await page.reload();
  await ready(page);
  assert.equal(await page.inputValue('#endpoint'), 'http://127.0.0.1:9/last');
  assert.equal(await shareLink(page, 'variables'), before);
  assert.equal(await page.inputValue('#example'), '');
});

pageTest('Reset asks first, then goes back to the first example and empties the storage', async ({ page }) => {
  const first = await shareLink(page, 'variables', 'endpoint');
  await fillIn(page);
  await stored(page, '127.0.0.1:9/mine');
  await page.evaluate(() => localStorage.setItem('another-site', 'kept'));
  const work = await storage(page);

  await page.click('#reset');
  await page.keyboard.press('Escape');
  assert.deepEqual(await storage(page), work);

  await page.click('#reset');
  await page.locator('#ask').getByRole('button', { name: 'Reset' }).click();
  await eventually(() => page.inputValue('#example'), 'viewer');
  await generated(page);
  assert.equal(await shareLink(page, 'variables', 'endpoint'), first);
  assert.deepEqual(await storage(page), { 'another-site': 'kept' });
  await page.reload();
  await ready(page);
  assert.equal(await shareLink(page, 'variables', 'endpoint'), first);
});

pageTest('choosing an example asks before it replaces own work', async ({ page }) => {
  await type(page, 'Operations', 'query Own { viewer { id } }');
  await page.selectOption('#example', 'union');
  await page.locator('#ask').getByRole('button', { name: 'Cancel' }).click();
  assert.deepEqual(await shown(page, 'Operations'), ['query Own { viewer { id } }']);
  await eventually(() => page.inputValue('#example'), '');
  await page.selectOption('#example', 'union');
  await page.locator('#ask').getByRole('button', { name: 'Replace' }).click();
  await eventually(() => text(page, '#output-path'), 'lib/__generated__/search.graphql.dart');
});

for (const [name, breakStorage] of [
  ['blocked', () => Object.defineProperty(window, 'localStorage', { get() { throw new DOMException('blocked', 'SecurityError'); } })],
  ['full', () => { Storage.prototype.setItem = () => { throw new DOMException('full', 'QuotaExceededError'); }; }],
] as [string, () => void][]) {
  test(`with storage ${name}, the page works and says that it cannot save`, async () => {
    const { page, recording } = await openPage(browser, { permissions: ['clipboard-read', 'clipboard-write'] });
    await page.addInitScript(breakStorage);
    await page.goto(`${site.url}playground/`);
    await ready(page);
    await type(page, 'Operations', 'query Own { viewer { id } }');
    await waitForText(page, '#toast', 'Not saved');
    await eventually(async () => (await copied(page)).includes('class Own'), true);
    // A message about copying lasts 4 seconds. The warning outlives it.
    await page.click('#copy-dart');
    await waitForText(page, '#toast', 'Generated Dart copied.');
    await type(page, 'Operations', 'query Next { viewer { id } }');
    await waitForText(page, '#toast', 'Not saved');
    await pause(4200);
    assert.match(await text(page, '#toast'), /^Not saved/);
    await page.click('#copy-dart');
    await waitForText(page, '#toast', 'Generated Dart copied.');
    await waitForText(page, '#toast', 'Not saved');
    checkRecording(recording);
    await page.context().close();
  });
}

// --- Keyboard, names and small screens ----------------------------------------

const focused = (page: Page) => page.evaluate(() => document.activeElement!.id);

pageTest('arrow keys move between tabs and show their panels', async ({ page }) => {
  await page.focus('#tab-operations');
  for (const [key, tab] of [['ArrowLeft', 'schema'], ['ArrowLeft', 'options'], ['Home', 'schema'], ['End', 'options'], ['ArrowRight', 'schema']]) {
    await page.keyboard.press(key);
    assert.equal(await focused(page), `tab-${tab}`);
    assert.ok(await page.locator(`#panel-${tab}`).isVisible());
    assert.equal(await page.locator('#input-tabs [aria-selected=true]').getAttribute('id'), `tab-${tab}`);
    assert.equal(await page.locator('#input-tabs [tabindex="0"]').count(), 1);
  }
});

pageTest('the Tab key leaves every editor', async ({ page }) => {
  for (const editor of ['Operations', 'Generated Dart', 'Variables', 'Response']) {
    const box = page.getByRole('textbox', { name: editor, exact: true });
    const before = await shown(page, editor);
    await box.focus();
    await page.keyboard.press('Tab');
    assert.equal(await box.evaluate((element) => element.closest('.editor')!.contains(document.activeElement)), false, editor);
    assert.deepEqual(await shown(page, editor), before);
  }
});

pageTest('Escape closes the dialogs and returns the focus', async ({ page }) => {
  for (const [button, dialog] of [['reset', 'ask'], ['share', 'share-dialog']]) {
    await page.focus(`#${button}`);
    await page.keyboard.press('Enter');
    await page.locator(`#${dialog}[open]`).waitFor();
    assert.ok(await page.evaluate((id) => document.getElementById(id)!.contains(document.activeElement), dialog));
    await page.keyboard.press('Escape');
    await page.locator(`#${dialog}:not([open])`).waitFor({ state: 'attached' });
    assert.equal(await focused(page), button);
  }
});

pageTest('every control has a name for screen readers', async ({ page }) => {
  const session = await page.context().newCDPSession(page);
  const controls = /^(button|checkbox|combobox|dialog|link|tab|tablist|tabpanel|textbox|region)$/;
  const check = async (where: string) => {
    const { nodes } = await session.send('Accessibility.getFullAXTree');
    const found = nodes.filter(({ ignored, role }) => !ignored && controls.test(String(role?.value)));
    assert.ok(found.length >= 3, `${found.length} controls in ${where}`);
    const nameless = found.filter(({ name }) => !String(name?.value ?? '').trim());
    assert.deepEqual(nameless.map(({ role, backendDOMNodeId }) => [role?.value, backendDOMNodeId]), [], where);
  };
  await page.click('#add-header');
  for (const tab of ['schema', 'operations', 'fragments', 'options', 'yaml', 'project']) {
    await page.click(`#tab-${tab}`);
    if (tab === 'options') await page.click('#add-scalar');
    await check(tab);
  }
  await page.click('#share');
  await check('the Share dialog');
  await page.click('#share-close');
  await page.click('#reset');
  await check('the Reset dialog');
});

pageTest('nothing is wider than a small screen', async ({ page }) => {
  await page.click('#add-header');
  await page.getByLabel('Header name').fill('Cookie');
  await type(page, 'Operations', `query Q { ${'a'.repeat(300)} }`);
  await failed(page, 'a'.repeat(300));
  const fits = async (where: string) => {
    const [content, screen] = await page.evaluate(() => [document.documentElement.scrollWidth, document.documentElement.clientWidth]);
    assert.ok(content <= screen, `${where}: ${content} px on a ${screen} px screen`);
  };
  for (const width of [390, 320]) {
    await page.setViewportSize({ width, height: 800 });
    for (const tab of ['schema', 'operations', 'fragments', 'options', 'dart', 'yaml', 'project']) {
      await page.click(`#tab-${tab}`);
      if (tab === 'options' && (await page.locator('.scalar-row').count()) === 0) await page.click('#add-scalar');
      await fits(`${tab} at ${width}`);
    }
    await page.click('#share');
    await fits(`the Share dialog at ${width}`);
    const box = (await page.locator('#share-dialog').boundingBox())!;
    assert.ok(box.x >= 0 && box.x + box.width <= width, `the Share dialog is ${box.width} px wide at ${width}`);
    await page.click('#share-close');
  }
});
