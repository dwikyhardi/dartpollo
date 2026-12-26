// A GraphQL server for the tests, on this computer only. Every path allows
// other websites (CORS) unless stated.
//
//   /graphql           answers queries, mutations and introspection
//   /errors            200 with GraphQL errors and no data
//   /http-error        500 with an HTML page
//   /unauthorized      401 with a JSON message
//   /no-cors           like /graphql, but does not allow other websites
//   /no-introspection  like /graphql, but refuses introspection
//   /older             like /graphql, but does not know `isRepeatable`
//   /slow              never answers
//   /slow-body         starts an answer and never finishes it
//   /broken            closes the connection in the middle of an answer
//   /wide              30 KB of JSON in 10,000 characters
//   /big               3 MB of JSON, under the page's limit
//   /large             12 MB of JSON, over the page's limit
//   /redirect          307 to /graphql
//   /tricky            like /graphql, with every text trying to run as code
//   /tricky-error      200 with a GraphQL error trying to run as code
//   /not-json          200 with an HTML page
//   /deep              JSON nested too deeply to lay out
import { createServer, type IncomingHttpHeaders, type ServerResponse } from 'node:http';
import type { AddressInfo } from 'node:net';

export interface RecordedRequest {
  method: string;
  path: string;
  headers: IncomingHttpHeaders;
  body: string;
}

/** Runs `window.hacked = true` when any of it is treated as code. */
export const trickyText =
  '</script><script>window.hacked = true</script><img src=x onerror="window.hacked = true"> javascript:window.hacked=true """ } type Evil { a: Int }\n"""';

const scalar = (name: string) => ({ kind: 'SCALAR', name, ofType: null });
const required = (ofType: object) => ({ kind: 'NON_NULL', name: null, ofType });
const user = { kind: 'OBJECT', name: 'User', ofType: null };

function introspection(text: string | null) {
  const field = (name: string, type: object, args: object[] = []) => ({
    name,
    description: text,
    args,
    type,
    isDeprecated: text !== null,
    deprecationReason: text,
  });
  const object = (name: string, fields: object[]) => ({
    kind: 'OBJECT',
    name,
    description: text,
    fields,
    inputFields: null,
    interfaces: [],
    enumValues: null,
    possibleTypes: null,
  });
  const builtIn = (name: string) => ({ ...object(name, []), kind: 'SCALAR', fields: null, interfaces: null });
  const login = { name: 'login', description: text, type: required(scalar('String')), defaultValue: null };
  return {
    __schema: {
      queryType: { name: 'Query' },
      mutationType: { name: 'Mutation' },
      subscriptionType: null,
      types: [
        object('Query', [field('viewer', required(user))]),
        object('Mutation', [field('rename', required(user), [login])]),
        object('User', [field('id', required(scalar('ID'))), field('login', required(scalar('String')))]),
        builtIn('ID'),
        builtIn('String'),
        builtIn('Boolean'),
      ],
      directives: [],
    },
  };
}

function answer(body: string, text: string | null) {
  const { query = '', variables } = JSON.parse(body) as { query?: string; variables?: { login?: string } };
  if (query.includes('__schema')) return { data: introspection(text) };
  const result = { id: 'user-1', login: text ?? variables?.login ?? 'octocat' };
  return { data: query.trimStart().startsWith('mutation') ? { rename: result } : { viewer: result } };
}

function respond(path: string, body: string, response: ServerResponse): void {
  const json = (value: unknown, status = 200) => {
    response.writeHead(status, { 'content-type': 'application/json' }).end(JSON.stringify(value));
  };
  const html = (status: number) => {
    response.writeHead(status, { 'content-type': 'text/html' }).end('<!doctype html><h1>Not a GraphQL answer</h1>');
  };
  switch (path) {
    case '/graphql':
    case '/no-cors':
      return json(answer(body, null));
    case '/tricky':
      return json(answer(body, trickyText));
    case '/no-introspection':
      return body.includes('__schema')
        ? json({ errors: [{ message: 'GraphQL introspection is not allowed by Apollo Server, but the query contained __schema or __type.' }] }, 400)
        : json(answer(body, null));
    case '/older':
      return body.includes('isRepeatable')
        ? json({ errors: [{ message: 'Cannot query field "isRepeatable" on type "__Directive".' }] }, 400)
        : json(answer(body, null));
    case '/errors':
      return json({ errors: [{ message: 'Viewer is not available', path: ['viewer'] }], data: null });
    case '/tricky-error':
      return json({ errors: [{ message: trickyText }] });
    case '/http-error':
      return html(500);
    case '/not-json':
      return html(200);
    case '/unauthorized':
      return json({ message: 'Bad credentials' }, 401);
    case '/redirect':
      response.writeHead(307, { location: '/graphql' }).end();
      return;
    case '/slow':
      return;
    case '/slow-body':
      response.writeHead(200, { 'content-type': 'application/json' }).write('{"data":');
      return;
    case '/broken':
      response.writeHead(200, { 'content-type': 'application/json', 'content-length': '1000' });
      response.write('{"data":', () => response.destroy());
      return;
    case '/deep':
      response.writeHead(200, { 'content-type': 'application/json' });
      response.end(`{"data":${'['.repeat(20_000)}${']'.repeat(20_000)}}`);
      return;
    case '/wide':
      return json({ data: { text: '字'.repeat(10_000) } });
    case '/big':
      return json({ data: { text: 'x'.repeat(3_000_000) } });
    case '/large':
      return json({ data: { text: 'x'.repeat(12_000_000) } });
    default:
      response.writeHead(404).end();
  }
}

export async function startGraphqlServer() {
  const requests: RecordedRequest[] = [];
  const server = createServer(async (request, response) => {
    const path = request.url ?? '/';
    let body = '';
    for await (const chunk of request.setEncoding('utf8')) body += chunk;
    requests.push({ method: request.method ?? '', path, headers: request.headers, body });

    if (path !== '/no-cors') {
      response.setHeader('access-control-allow-origin', request.headers.origin ?? '*');
      response.setHeader('access-control-allow-headers', request.headers['access-control-request-headers'] ?? '*');
    }
    if (request.method === 'OPTIONS') response.writeHead(204).end();
    else respond(path, body, response);
  });
  await new Promise<void>((resolve) => server.listen(0, '127.0.0.1', resolve));
  return {
    origin: `http://127.0.0.1:${(server.address() as AddressInfo).port}`,
    requests,
    close: () =>
      new Promise<void>((resolve) => {
        server.close(() => resolve());
        server.closeAllConnections();
      }),
  };
}
