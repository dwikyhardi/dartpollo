import assert from 'node:assert/strict';
import { after, before, beforeEach, test } from 'node:test';
import {
  checkEndpoint,
  checkHeader,
  describeSchemaFailure,
  needsHeaderConfirmation,
  send,
  type Outcome,
} from '../../src/playground/request.ts';
import type { Header } from '../../src/playground/types.ts';
import { startGraphqlServer, trickyText } from '../graphql-server.ts';

const query = { query: 'query Viewer { viewer { id login } }', operationName: 'Viewer' };
const secret = 'Bearer top-secret-value';
const header = (name: string, value: string, enabled = true): Header => ({ name, value, enabled });

let server: Awaited<ReturnType<typeof startGraphqlServer>>;
before(async () => {
  server = await startGraphqlServer();
});
after(() => server.close());
beforeEach(() => {
  server.requests.length = 0;
});

const run = (path: string, { payload = query, headers = [] as Header[], signal = new AbortController().signal } = {}) =>
  send(new URL(path, server.origin), payload, headers, signal);

function response(outcome: Outcome) {
  assert.equal(outcome.kind, 'response', JSON.stringify(outcome));
  return outcome as Extract<Outcome, { kind: 'response' }>;
}
function problem(outcome: Outcome) {
  assert.equal(outcome.kind, 'problem', JSON.stringify(outcome).slice(0, 300));
  return outcome as Extract<Outcome, { kind: 'problem' }>;
}

async function withFetch<T>(fake: typeof fetch, action: () => Promise<T>): Promise<T> {
  const real = globalThis.fetch;
  globalThis.fetch = fake;
  try {
    return await action();
  } finally {
    globalThis.fetch = real;
  }
}

test('a query gives its data, status and time', async () => {
  const outcome = response(await run('/graphql', { payload: { ...query, variables: { a: 1 } } as typeof query }));
  assert.equal(outcome.status, 200);
  assert.deepEqual(outcome.body, { data: { viewer: { id: 'user-1', login: 'octocat' } } });
  assert.ok(outcome.milliseconds > 0);
  const [request] = server.requests;
  assert.equal(request.method, 'POST');
  assert.deepEqual(JSON.parse(request.body), { ...query, variables: { a: 1 } });
  assert.equal(request.headers['content-type'], 'application/json');
  assert.match(request.headers.accept ?? '', /graphql-response\+json/);
});

test('the request carries no cookies or referrer and follows no redirect', async () => {
  let options: RequestInit = {};
  await withFetch(
    async (_, init) => {
      options = init ?? {};
      return new Response('{}');
    },
    () => run('/graphql'),
  );
  const { credentials, referrerPolicy, redirect, cache, mode } = options;
  assert.deepEqual(
    { credentials, referrerPolicy, redirect, cache, mode },
    { credentials: 'omit', referrerPolicy: 'no-referrer', redirect: 'manual', cache: 'no-store', mode: 'cors' },
  );
});

test('a redirect is explained, and nothing reaches its target', async () => {
  await run('/redirect', { headers: [header('Authorization', secret)] });
  assert.deepEqual(server.requests.map(({ path }) => path), ['/redirect']);
  const redirected = { type: 'opaqueredirect', status: 0, body: null } as Response;
  const outcome = problem(await withFetch(async () => redirected, () => run('/redirect')));
  assert.match(outcome.title, /redirect/);
  assert.match(outcome.detail, /final address/);
});

test('only enabled headers with a name are sent, and they replace the defaults', async () => {
  await run('/graphql', {
    headers: [
      header(' Authorization ', secret),
      header('X-Off', 'no', false),
      header('', 'no name'),
      header('content-type', 'application/json; charset=utf-8'),
    ],
  });
  const { headers } = server.requests[0];
  assert.equal(headers.authorization, secret);
  assert.equal(headers['x-off'], undefined);
  assert.equal(headers['content-type'], 'application/json; charset=utf-8');
  assert.ok(!JSON.stringify(headers).includes('no name'));
});

test('an invalid header stops the request without repeating what was typed', async () => {
  for (const bad of [header('X-Token', `${secret}\nmore`), header(`Authorization: ${secret}`, ''), header('X-Token', `${secret} \u2713`)]) {
    const outcome = problem(await run('/graphql', { headers: [header('X-Fine', 'a'), bad] }));
    assert.match(outcome.detail, /^Header 2: /);
    assert.ok(!JSON.stringify(outcome).includes('top-secret'));
    assert.ok(!checkHeader(bad)?.includes('top-secret'));
  }
  assert.equal(server.requests.length, 0);
});

test('GraphQL errors and HTTP errors are responses', async () => {
  assert.equal(response(await run('/errors')).status, 200);
  const failed = response(await run('/http-error'));
  assert.equal(failed.status, 500);
  assert.equal(failed.body, undefined);
  assert.match(failed.text, /<h1>/);
});

test('hostile text arrives unchanged, as text', async () => {
  const { body } = response(await run('/tricky'));
  assert.equal((body as { data: { viewer: { login: string } } }).data.viewer.login, trickyText);
});

test('a big response is complete, and one over the limit is cut off', async () => {
  const big = response(await run('/big'));
  assert.equal(big.truncated, false);
  assert.ok(big.body && big.text.length > 3_000_000);
  const large = response(await run('/large'));
  assert.equal(large.truncated, true);
  assert.equal(large.body, undefined);
  assert.equal(large.text.length, 10 * 1024 * 1024);
});

test('cancelling works before and during the answer', async () => {
  for (const path of ['/slow', '/slow-body']) {
    const controller = new AbortController();
    const pending = run(path, { signal: controller.signal });
    while (!server.requests.some((request) => request.path === path)) await new Promise((resolve) => setTimeout(resolve, 5));
    await new Promise((resolve) => setTimeout(resolve, 50));
    controller.abort();
    assert.deepEqual(await pending, { kind: 'cancelled' });
  }
  assert.deepEqual(await run('/graphql', { signal: AbortSignal.abort() }), { kind: 'cancelled' });
});

test('a connection that ends early is not blamed on CORS', async () => {
  const outcome = problem(await run('/broken'));
  assert.match(outcome.title, /stopped early/);
});

test('an unexplained failure names CORS, the way out, and the other causes', async () => {
  const closed = await startGraphqlServer();
  await closed.close();
  const { detail } = problem(await send(new URL(closed.origin), query, [header('X-Token', secret)], new AbortController().signal));
  for (const part of [/CORS/, /Content-Type/, /open the \.graphql/, /not running/]) assert.match(detail, part);
  assert.ok(!/proxy/i.test(detail) && !detail.includes('top-secret'));
});

test('addresses are checked before anything is sent', () => {
  const page = (protocol: string) => (text: string) => {
    const result = checkEndpoint(text, { protocol });
    return 'url' in result ? `${result.url}${result.warning ? ' (warning)' : ''}` : `problem: ${result.problem}`;
  };
  const https = page('https:');
  assert.equal(https(' https://example.com/graphql#part '), 'https://example.com/graphql');
  assert.equal(https('http://localhost:4000/'), 'http://localhost:4000/ (warning)');
  assert.equal(https('http://127.0.0.1:4000/'), 'http://127.0.0.1:4000/ (warning)');
  assert.equal(https('http://[::1]:4000/'), 'http://[::1]:4000/ (warning)');
  assert.match(https('http://example.com/'), /problem: .*plain http/);
  assert.match(https('http://localhost.example.com/'), /problem: .*plain http/);
  assert.equal(page('http:')('http://example.com/'), 'http://example.com/');
  for (const text of ['', '  ', 'example.com/graphql', 'localhost:4000', 'ws://example.com', 'javascript:alert(1)', 'https://']) {
    assert.match(https(text), /^problem: /, text);
  }
  const withPassword = https('https://ada:hunter2@example.com/');
  assert.match(withPassword, /problem: .*Authorization header/);
  assert.ok(!withPassword.includes('hunter2'));
});

test('headers a page cannot set, and broken rows, get a warning', () => {
  for (const name of ['Cookie', 'host', 'Origin', 'Content-Length', 'Referer', 'Sec-Fetch-Mode', 'Proxy-Authorization']) {
    assert.match(checkHeader(header(name, 'x')) ?? '', /cannot set/, name);
  }
  for (const fine of [header('Authorization', secret), header('X-Security', 'a'), header('', '')]) assert.equal(checkHeader(fine), null);
  assert.match(checkHeader(header('', 'x')) ?? '', /no name/);
});

test('the reason for a missing schema is explained', async () => {
  const introspect = async (path: string) =>
    describeSchemaFailure(await run(path, { payload: { query: '{ __schema { types { name } } }' } as typeof query }));
  const titles: [string, RegExp][] = [
    ['/no-introspection', /does not share its schema/],
    ['/unauthorized', /refused access/],
    ['/http-error', /status 500/],
    ['/not-json', /not JSON/],
    ['/large', /too large/],
    ['/errors', /holds no schema/],
  ];
  assert.equal(await introspect('/graphql'), null);
  for (const [path, title] of titles) {
    const failure = await introspect(path);
    assert.match(failure?.title ?? '', title, path);
    assert.match(failure?.detail ?? '', /open the \.graphql/, path);
  }
  assert.match((await introspect('/errors'))?.detail ?? '', /The server said: Viewer is not available/);
});

test('introspection messages of other servers are recognised, and long ones are cut', () => {
  const answered = (message: string, status = 200) =>
    describeSchemaFailure({
      kind: 'response',
      status,
      statusText: '',
      milliseconds: 1,
      text: '',
      body: { errors: [{ message }], data: null },
      truncated: false,
    });
  for (const message of [
    "field '__schema' not found in type: 'query_root'",
    'Cannot query field "__schema" on type "Query".',
    'GraphQL introspection has been disabled, but the requested query contained the field "__schema".',
  ]) {
    assert.match(answered(message)?.title ?? '', /does not share its schema/, message);
  }
  assert.match(answered('introspection is off', 403)?.title ?? '', /does not share its schema/);
  assert.ok((answered('word '.repeat(5000))?.detail.length ?? 9999) < 600);
  assert.ok(describeSchemaFailure({ kind: 'cancelled' }));
});

test('headers need a confirmation only for the address a link brought', () => {
  const linked = new URL('https://other.example/graphql');
  const token = [header('Authorization', secret)];
  assert.equal(needsHeaderConfirmation('other.example', linked, token), true);
  assert.equal(needsHeaderConfirmation('other.example', new URL('http://other.example:8080/'), token), true);
  assert.equal(needsHeaderConfirmation('other.example', new URL('https://mine.example/'), token), false);
  assert.equal(needsHeaderConfirmation(undefined, linked, token), false);
  for (const idle of [header('Authorization', secret, false), header('Authorization', ''), header('', secret)]) {
    assert.equal(needsHeaderConfirmation('other.example', linked, [idle]), false);
  }
});
