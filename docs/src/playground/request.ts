import type { Header } from './types.ts';

export interface Explanation {
  title: string;
  detail: string;
}

export type Outcome =
  | {
      kind: 'response';
      status: number;
      statusText: string;
      milliseconds: number;
      text: string;
      /** The size of [text] as it was received. */
      bytes: number;
      /** The parsed JSON, or undefined when it is not JSON or was cut off. */
      body: unknown;
      truncated: boolean;
    }
  | { kind: 'cancelled' }
  | ({ kind: 'problem' } & Explanation);

export interface Payload {
  query: string;
  operationName?: string;
  variables?: unknown;
}

const maxResponseBytes = 10 * 1024 * 1024;
const openFileInstead = 'You can also download the schema another way and open the .graphql or introspection .json file here.';

const localHost = /^(localhost|.+\.localhost|127(\.\d+){3}|\[::1\])$/;

/** Reads the typed address, or explains why a request to it cannot work. */
export function checkEndpoint(
  text: string,
  page: { protocol: string } | undefined = globalThis.location,
): { url: URL; warning?: string } | { problem: string } {
  const address = text.trim();
  if (!address) return { problem: 'Enter the address of a GraphQL server.' };
  if (!/^https?:\/\//i.test(address)) {
    return { problem: 'The address must start with https:// or http://, for example https://example.com/graphql.' };
  }
  if (!URL.canParse(address)) return { problem: 'This is not a complete web address.' };

  const url = new URL(address);
  if (url.username || url.password) {
    return {
      problem: 'Remove the user name and password from the address. Browsers refuse such addresses, and they would end up in share links. Use an Authorization header instead.',
    };
  }
  url.hash = '';
  if (page?.protocol === 'https:' && url.protocol === 'http:') {
    if (!localHost.test(url.hostname)) {
      return {
        problem: 'This page uses https, so the browser blocks requests to plain http addresses. Use the https address of the server, or open a schema file.',
      };
    }
    return { url, warning: 'Some browsers block requests from an https page to a local http server, or ask for permission first.' };
  }
  return { url };
}

// https://fetch.spec.whatwg.org/#forbidden-request-header
const forbidden = new Set([
  'accept-charset', 'accept-encoding', 'access-control-request-headers', 'access-control-request-method',
  'access-control-request-private-network', 'connection', 'content-length', 'cookie', 'cookie2', 'date', 'dnt',
  'expect', 'host', 'keep-alive', 'origin', 'referer', 'set-cookie', 'te', 'trailer', 'transfer-encoding',
  'upgrade', 'via',
]);

function isValid(name: string, value: string): boolean {
  try {
    new Headers([[name, value]]);
    return true;
  } catch {
    return false;
  }
}

/**
 * A warning for one header row, or null. It never repeats what was typed in an
 * invalid row, because a whole `Authorization: …` line may be in the name.
 */
export function checkHeader({ name, value }: Header): string | null {
  const key = name.trim();
  if (!key) return value ? 'This header has no name, so it is not sent.' : null;
  if (!isValid(key, '')) return 'This is not a valid header name. Put only the name here, without a colon or spaces.';
  if (forbidden.has(key.toLowerCase()) || /^(proxy|sec)-/i.test(key)) {
    return `Web pages cannot set ${key}. The browser leaves it out of the request.`;
  }
  if (!isValid(key, value)) return 'This value has a line break or a character that headers cannot carry.';
  return null;
}

const used = (header: Header) => header.enabled && header.name.trim() !== '';

/** Sends one operation straight to [endpoint]. Call only after a click. */
export async function send(
  endpoint: URL,
  payload: Payload,
  headers: Header[],
  signal: AbortSignal,
): Promise<Outcome> {
  const sent = new Headers();
  for (const [index, header] of headers.entries()) {
    if (!used(header)) continue;
    const name = header.name.trim();
    if (!isValid(name, header.value)) {
      return { kind: 'problem', title: 'A header cannot be sent', detail: `Header ${index + 1}: ${checkHeader(header)}` };
    }
    sent.append(name, header.value);
  }
  if (!sent.has('content-type')) sent.set('content-type', 'application/json');
  if (!sent.has('accept')) sent.set('accept', 'application/graphql-response+json, application/json;q=0.9');

  const started = performance.now();
  let response: Response | undefined;
  try {
    response = await fetch(endpoint, {
      method: 'POST',
      body: JSON.stringify(payload),
      headers: sent,
      mode: 'cors',
      credentials: 'omit',
      referrerPolicy: 'no-referrer',
      redirect: 'manual',
      cache: 'no-store',
      signal,
    });
    if (response.type === 'opaqueredirect') {
      return {
        kind: 'problem',
        title: 'The server sent a redirect',
        detail: 'It was not followed, so your operation and headers went only to the address you typed. Enter the final address of the server.',
      };
    }
    const { text, bytes, truncated } = await readBody(response);
    return {
      kind: 'response',
      status: response.status,
      // Set by the server, and a very long word would freeze the page.
      statusText: response.statusText.slice(0, 100),
      milliseconds: performance.now() - started,
      text,
      bytes,
      body: truncated ? undefined : parse(text),
      truncated,
    };
  } catch {
    if (signal.aborted) return { kind: 'cancelled' };
    if (response) {
      return {
        kind: 'problem',
        title: 'The response stopped early',
        detail: `The server answered with status ${response.status}, but the connection ended before the whole response arrived.`,
      };
    }
    return {
      kind: 'problem',
      title: 'The browser could not read an answer',
      detail:
        'The browser gives no reason. The most likely cause is that the server does not allow requests from other websites (CORS). ' +
        `On the server, allow the origin ${globalThis.location?.origin ?? 'of this page'} and the Content-Type header, plus any header you added. ` +
        `${openFileInstead} Other causes: a wrong address, a server that is not running, or no connection.`,
    };
  }
}

async function readBody(response: Response): Promise<{ text: string; bytes: number; truncated: boolean }> {
  const reader = response.body?.getReader();
  const decoder = new TextDecoder();
  let text = '';
  let left = maxResponseBytes;
  while (reader) {
    const { done, value } = await reader.read();
    if (done) break;
    text += decoder.decode(value.subarray(0, left), { stream: true });
    if (value.length > left) {
      // Stops the download; a failure to stop changes nothing for the reader.
      reader.cancel().catch(() => {});
      return { text, bytes: maxResponseBytes, truncated: true };
    }
    left -= value.length;
  }
  return { text: text + decoder.decode(), bytes: maxResponseBytes - left, truncated: false };
}

function parse(text: string): unknown {
  try {
    return JSON.parse(text);
  } catch {
    return undefined;
  }
}

/** Follows [keys] through untrusted JSON. */
const at = (value: unknown, ...keys: string[]): unknown =>
  keys.reduce<unknown>((found, key) => (found as Record<string, unknown> | null | undefined)?.[key], value);

function serverMessage(body: unknown): string {
  const message = [at(body, 'errors', '0', 'message'), at(body, 'errors', '0'), at(body, 'message'), at(body, 'error')].find(
    (candidate): candidate is string => typeof candidate === 'string' && candidate.trim() !== '',
  );
  if (!message) return '';
  const line = message.replace(/\s+/g, ' ').trim();
  return ` The server said: ${line.length > 300 ? `${line.slice(0, 300)}…` : line}`;
}

/** Why an introspection request gave no schema, or null when it did. */
export function describeSchemaFailure(outcome: Outcome): Explanation | null {
  if (outcome.kind === 'cancelled') return { title: 'Loading was cancelled', detail: 'The schema was not changed.' };
  if (outcome.kind === 'problem') return { title: outcome.title, detail: outcome.detail };

  const { status, statusText, body, truncated } = outcome;
  const schema = at(body, 'data', '__schema');
  if (typeof schema === 'object' && schema !== null) return null;

  const said = serverMessage(body);
  if (truncated) {
    return { title: 'The schema is too large to load here', detail: `The answer is over 10 MB. ${openFileInstead}` };
  }
  // Apollo and graphql-js name introspection; Hasura and others report an unknown field.
  if (/introspection|__schema|__type\b/i.test(said)) {
    return { title: 'This server does not share its schema', detail: `Introspection is switched off there.${said} ${openFileInstead}` };
  }
  if (status === 401 || status === 403) {
    return {
      title: 'The server refused access',
      detail: `It answered with status ${status}. Check the Authorization header, or whether you may read the schema.${said} ${openFileInstead}`,
    };
  }
  if (status < 200 || status > 299) {
    return { title: `The server answered with status ${status}`, detail: `${statusText || 'It gave no schema'}.${said} ${openFileInstead}` };
  }
  if (body === undefined) {
    return { title: 'The answer is not JSON', detail: `Check that this is the address of the GraphQL API and not of a web page. ${openFileInstead}` };
  }
  return { title: 'The answer holds no schema', detail: `Introspection may be switched off on this server.${said} ${openFileInstead}` };
}

/**
 * Whether headers would go to an address that came from a share link. A link
 * must not be able to make someone send a token to another server.
 */
export function needsHeaderConfirmation(linkHost: string | undefined, endpoint: URL, headers: Header[]): boolean {
  return linkHost === endpoint.hostname && headers.some((header) => used(header) && header.value.trim() !== '');
}
