import {
  defaultOptions,
  fragmentsPath,
  operationsPath,
  projectFiles,
  schemaPath,
  type Options,
} from './build-yaml.ts';
import { $, announce, ask, button, copy, h, unwarn, warn, wireTabs } from './dom.ts';
import { createEditor, type Editor, type Place } from './editor.ts';
import generatorUrl from './generated/generator.js?url';
import { GeneratorStopped, createGenerator } from './generator-client.ts';
import {
  checkEndpoint,
  describeSchemaFailure,
  needsHeaderConfirmation,
  send,
  type Outcome,
  type Payload,
} from './request.ts';
import { addHeader, addScalar, showHeaders, showScalars } from './rows.ts';
import { decodeShare, encodeShare, keepShaped, maxFieldLength, maxLinkLength } from './share.ts';
import { clearAll, forgetHeaders, loadHeaders, loadWork, saveHeaders, saveWork } from './storage.ts';
import type { GeneratorProblem, GeneratorResult, Header, Operation, Shared, Work } from './types.ts';

const root = $('playground');
const examples: { id: string; work: Work }[] = JSON.parse($('examples').textContent!);
const askGenerator = createGenerator(generatorUrl, Number(root.dataset.timeLimit) || 15_000);

const exampleSelect = $<HTMLSelectElement>('example');
const endpoint = $<HTMLInputElement>('endpoint');
const remember = $<HTMLInputElement>('remember');
const operationSelect = $<HTMLSelectElement>('operation');
const runButton = $<HTMLButtonElement>('run');
const cancelButton = $<HTMLButtonElement>('cancel');
const loadButton = $<HTMLButtonElement>('load-schema');
const optionInputs = Array.from(root.querySelectorAll<HTMLInputElement | HTMLSelectElement>('[data-option]'));

const selectInput = wireTabs($('input-tabs'));
const selectOutput = wireTabs($('output-tabs'));

const editors = {
  schema: createEditor($('schema'), 'Schema', 'graphql', () => changed()),
  operations: createEditor($('operations'), 'Operations', 'graphql', () => changed()),
  fragments: createEditor($('fragments'), 'Fragments', 'graphql', () => changed()),
  variables: createEditor($('variables'), 'Variables', 'json', () => changed(false)),
};
const dartView = createEditor($('dart'), 'Generated Dart', 'dart');
const yamlView = createEditor($('yaml'), 'build.yaml', 'yaml');
const responseView = createEditor($('response'), 'Response', 'json');

let options: Options = structuredClone(defaultOptions);
let linkHost: string | undefined;
const headers: Header[] = loadHeaders() ?? [];

function note(id: string, text: string | null | undefined): void {
  $(id).textContent = text ?? '';
  $(id).hidden = !text;
}

// --- The visitor's work -----------------------------------------------------

const collect = (): Work => ({
  schema: editors.schema.text(),
  operations: editors.operations.text(),
  fragments: editors.fragments.text(),
  options,
  variables: editors.variables.text(),
  endpoint: endpoint.value,
  linkHost,
});

/** Reads a web address. Anything else gives undefined, so a link cannot bring in one that needs fixing first. */
const webAddress = (address: string) =>
  /^https?:/i.test(address) && address.length <= maxFieldLength && URL.canParse(address) ? new URL(address) : undefined;

const matchingExample = (work: Work) =>
  examples.find(({ work: sample }) =>
    (['schema', 'operations', 'fragments', 'variables', 'endpoint'] as const).every((key) => sample[key] === work[key]) &&
    JSON.stringify(sample.options) === JSON.stringify(work.options));

/** Shows [work] in every field. Saves it only when [keep] is set. */
function setWork(work: Work, keep: boolean): void {
  // A question or answer that still waits belongs to the work it replaces.
  request?.abort(replacedWork);
  workNumber++;
  chosen = undefined;
  for (const key of ['schema', 'operations', 'fragments', 'variables'] as const) editors[key].setText(work[key]);
  options = structuredClone(work.options);
  endpoint.value = work.endpoint;
  linkHost = work.linkHost;
  for (const input of optionInputs) {
    const value = options[input.dataset.option as keyof Options];
    if (input instanceof HTMLInputElement && input.type === 'checkbox') input.checked = value as boolean;
    else input.value = value as string;
    input.removeAttribute('aria-invalid');
  }
  showScalars(options.scalars, changed);
  for (const id of ['endpoint-note', 'schema-note', 'variables-note', 'file-problem', 'response-note']) note(id, null);
  $('response-status').textContent = 'No request sent yet.';
  responseView.setText('');
  replaced = true;
  unsaved = keep;
  apply();
}

let timer: ReturnType<typeof setTimeout> | undefined;
let outdated = false;
let unsaved = false;
/** Changes when other work replaces everything on the page. */
let workNumber = 0;
/** Set while a shared version waits for a choice, so nothing overwrites the saved work. */
let ownWork: Work | null = null;

function changed(generates = true): void {
  outdated ||= generates;
  unsaved = true;
  clearTimeout(timer);
  timer = setTimeout(() => {
    if (outdated) apply();
    else keep();
  }, 300);
}

/** Saves and regenerates now instead of after the typing pause. */
function apply(): void {
  clearTimeout(timer);
  outdated = false;
  keep();
  void generate();
}

const notSaved = 'Not saved: the browser blocks storage, or this is too large for it.';

function keep(): void {
  timer = undefined;
  const work = collect();
  exampleSelect.value = matchingExample(work)?.id ?? '';
  if (!unsaved || ownWork) return;
  unsaved = false;
  if (saveWork(work)) unwarn(notSaved);
  else warn(notSaved);
}

addEventListener('pagehide', keep);

// --- Generating -------------------------------------------------------------

let running: Promise<void> | undefined;
let again = false;
let replaced = true;
let output: GeneratorResult['outputs'][number] | undefined;
let operations: Operation[] = [];
let readable = true;

/** Generates the newest text. Finishes when nothing newer is waiting. */
function generate(): Promise<void> {
  again = true;
  running ??= (async () => {
    try {
      while (again) {
        again = false;
        await generateOnce();
      }
    } finally {
      running = undefined;
      root.dataset.ready = '';
    }
  })();
  return running;
}

async function generateOnce(): Promise<void> {
  const work = collect();
  const before = workNumber;
  const project = projectFiles(work);
  yamlView.setText(project.buildYaml);
  showProject(project.files);

  const busy = setTimeout(() => status('busy', 'Generating…'), 400);
  const started = performance.now();
  let problem: GeneratorProblem | null;
  let result: GeneratorResult | undefined;
  try {
    result = await askGenerator(project);
    problem = result.error;
  } catch (error) {
    if (!(error instanceof GeneratorStopped)) throw error;
    problem = { message: error.message, path: null, line: null, column: null, scalar: null };
  } finally {
    clearTimeout(busy);
  }
  // Other work replaced this one, and its own run is waiting.
  if (before !== workNumber) return;

  if (!problem) {
    output = result!.outputs[0];
    showDart();
    const lines = output.content.split('\n').length;
    status('ok', `Generated ${lines} lines of Dart in ${Math.round(performance.now() - started)} ms.`);
  } else if (replaced) {
    output = undefined;
    showDart();
  }
  $('outdated').hidden = !problem || !output;
  showProblem(problem);
  showOperations(result?.operations ?? []);
  replaced = false;
}

const filesByPath = (): Record<string, { tab: string; name: string; editor: Editor }> => ({
  [schemaPath]: { tab: 'tab-schema', name: 'Schema', editor: editors.schema },
  [operationsPath(options)]: { tab: 'tab-operations', name: 'Operations', editor: editors.operations },
  [fragmentsPath]: { tab: 'tab-fragments', name: 'Fragments', editor: editors.fragments },
});

function showProblem(problem: GeneratorProblem | null): void {
  const file = problem?.path ? filesByPath()[problem.path] : undefined;
  const place: Place | undefined = problem?.line && problem.column ? { line: problem.line, column: problem.column } : undefined;
  for (const { tab, editor } of Object.values(filesByPath())) {
    const here = file?.editor === editor;
    editor.mark(here && place ? { message: problem!.message, ...place } : null);
    $(tab).querySelector('.mark')?.remove();
    if (here) $(tab).append(h('span', { class: 'mark' }, '!', h('span', { class: 'visually-hidden' }, ' has a problem')));
  }
  if (!problem) return announceLater('The code is up to date.');

  const where = file && place ? `${file.name}, line ${place.line}, column ${place.column}: ` : file ? `${file.name}: ` : '';
  const actions: HTMLElement[] = [];
  if (file) {
    actions.push(button('Go to the problem', () => {
      selectInput(file.tab);
      file.editor.goTo(place ?? { line: 1, column: 1 });
    }));
  }
  const { scalar } = problem;
  if (scalar) {
    actions.push(button(`Map ${scalar} to String`, () => {
      addScalar(options.scalars, scalar, changed);
      selectInput('tab-options');
      $('tab-options').focus();
      announce(`${scalar} is mapped to String under Options.`);
    }));
  }
  status('error', where + problem.message, actions);
  announceLater(where + problem.message);
}

function status(state: 'busy' | 'ok' | 'error', text: string, actions: HTMLElement[] = []): void {
  $('status').dataset.state = state;
  $('status-text').textContent = text;
  $('status-actions').replaceChildren(...actions);
}

let announced = '';
let announceTimer: ReturnType<typeof setTimeout> | undefined;

/** Announces a result only once it is new and typing has stopped. */
function announceLater(text: string): void {
  clearTimeout(announceTimer);
  if (text === announced) return;
  announceTimer = setTimeout(() => {
    announced = text;
    announce(text);
  }, 1500);
}

const fileName = (path: string) => path.split('/').at(-1)!;

function showDart(): void {
  const layout = readable && output?.readable != null;
  dartView.setText((layout ? output!.readable : output?.content) ?? '');
  const path = output?.path ?? `lib/__generated__/${fileName(operationsPath(options)).replace(/\.graphql$/, '.graphql.dart')}`;
  $('output-path').textContent = path;
  $('part-name').textContent = fileName(path).replace(/\.dart$/, '.g.dart');
  $('layout-note').textContent = !output
    ? 'The code appears here once the problem above is fixed.'
    : layout
      ? 'Readable changes only the layout. Copy and Download give the exact generated text.'
      : readable
        ? 'This file is too large to lay out, so it is shown exactly as generated.'
        : 'This is exactly what the generator writes.';
  for (const id of ['copy-dart', 'download']) $<HTMLButtonElement>(id).disabled = !output;
}

function showProject(files: Record<string, string>): void {
  const paths = Object.keys(files).flatMap((path, index) => (index ? [', ', h('code', {}, path)] : [h('code', {}, path)]));
  $('project-files').replaceChildren(...paths);
  $('operations-path').textContent = operationsPath(options);
  const { generatorVersion, runtimeVersion } = root.dataset;
  $('pub-add').textContent =
    `dart pub add ${options.generateHelpers ? `dartpollo:${runtimeVersion} ` : ''}equatable gql json_annotation ` +
    `dev:build_runner dev:dartpollo_generator:${generatorVersion} dev:json_serializable`;
}

/** The operation to run. Kept while the text has an error, so Run never moves to another one by itself. */
let chosen: Operation | undefined;

function showOperations(next: Operation[]): void {
  operations = next;
  operationSelect.replaceChildren(...next.map(({ name, type }) => h('option', {}, `${type} ${name ?? '(no name)'}`)));
  const same = next.filter(({ name, type }) => name === chosen?.name && type === chosen.type);
  const found = same.length === 1 ? same[0] : same.find(({ text }) => text === chosen?.text);
  const only = !chosen || next.length === 1 ? next[0] : undefined;
  operationSelect.selectedIndex = next.indexOf((found ?? only)!);
  chosen = operations[operationSelect.selectedIndex] ?? chosen;
  $('operation-field').hidden = next.length < 2;
  showRunState();
}

// --- Requests: only ever started by a click ---------------------------------

/** Why a request stopped when its answer must not be shown at all. */
const replacedWork = 'replaced';

/** Exists from the click until the answer is shown, so one click sends one request. */
let request: AbortController | undefined;

async function onRequest(from: HTMLButtonElement, action: (signal: AbortSignal) => Promise<void>): Promise<void> {
  if (request) return;
  request = new AbortController();
  showRunState();
  cancelButton.focus();
  try {
    await action(request.signal);
  } finally {
    const focusLost = [cancelButton, document.body].includes(document.activeElement as HTMLElement);
    request = undefined;
    showRunState();
    if (focusLost) from.focus();
  }
}

/** Where a request goes and with which headers, as they were at the click. */
interface Target {
  url: URL;
  linkHost: string | undefined;
  headers: Header[];
}

/** Reads the typed address, or explains the problem and returns undefined. */
function readTarget(): Target | undefined {
  const checked = checkEndpoint(endpoint.value);
  note('endpoint-note', 'problem' in checked ? checked.problem : checked.warning);
  if (!('problem' in checked)) return { url: checked.url, linkHost, headers: structuredClone(headers) };
  endpoint.focus();
  return undefined;
}

function showRunState(): void {
  const operation = operations[operationSelect.selectedIndex];
  const subscription = operation?.type === 'subscription';
  runButton.disabled = !operation || subscription || request !== undefined;
  loadButton.disabled = request !== undefined;
  cancelButton.hidden = request === undefined;
  $('run-note').textContent = subscription
    ? 'Subscriptions are not part of this version.'
    : operation
      ? ''
      : operations.length
        ? 'Choose the operation to send.'
        : 'Run needs a query or mutation that the generator can read.';
}

/**
 * Sends [payload], or returns undefined when the visitor decides against it.
 * [retry] may give another payload for the first answer, sent with the same headers.
 */
async function sendTo(
  target: Target,
  payload: Payload,
  signal: AbortSignal,
  retry?: (outcome: Outcome) => Payload | undefined,
): Promise<Outcome | undefined> {
  const { url } = target;
  let sent = target.headers;
  if (!signal.aborted && needsHeaderConfirmation(target.linkHost, url, sent)) {
    const names = sent.filter(({ enabled, name, value }) => enabled && name.trim() && value.trim()).map(({ name }) => name.trim());
    const choice = await ask(
      'Send your headers to this address?',
      [
        `The address ${url.href.length > 200 ? `${url.href.slice(0, 200)}…` : url.href} came from a shared link or an example. You did not type it.`,
        `These headers would be sent: ${names.join(', ')}.`,
        // Last, beside the buttons: a long address must not push the host out of view.
        `They would go to ${url.origin}.`,
      ],
      [
        { label: 'Send headers', value: 'with' },
        { label: 'Send without headers', value: 'without' },
      ],
    );
    if (choice === 'without') {
      sent = [];
    } else if (choice !== 'with') {
      return undefined;
    } else if (linkHost === url.hostname && !signal.aborted) {
      linkHost = undefined;
      changed(false);
    }
  }
  // An aborted signal makes this give up without sending.
  const outcome = await send(url, payload, sent, signal);
  const next = retry?.(outcome);
  return next ? send(url, next, sent, signal) : outcome;
}

function readVariables(): { variables?: unknown } | undefined {
  const text = editors.variables.text();
  const fail = (message: string, place: Place) => {
    note('variables-note', message);
    editors.variables.mark({ message, ...place });
    editors.variables.goTo(place);
    announce(message);
    return undefined;
  };
  note('variables-note', null);
  editors.variables.mark(null);
  if (!text.trim()) return {};
  try {
    const variables = JSON.parse(text);
    if (typeof variables === 'object' && variables !== null && !Array.isArray(variables)) return { variables };
    return fail('Variables must be a JSON object, for example {"id": 1}.', { line: 1, column: 1 });
  } catch (error) {
    // Browsers word this differently, and some give no position.
    const message = String((error as Error).message);
    const position = /position (\d+)/.exec(message);
    const named = /line (\d+) column (\d+)/.exec(message);
    const before = position ? text.slice(0, Number(position[1])).split('\n') : undefined;
    const place = before
      ? { line: before.length, column: before.at(-1)!.length + 1 }
      : named
        ? { line: Number(named[1]), column: Number(named[2]) }
        : { line: 1, column: 1 };
    return fail('The variables are not valid JSON, so nothing was sent.', place);
  }
}

async function runOperation(signal: AbortSignal): Promise<void> {
  const target = readTarget();
  if (!target) return;
  const variables = readVariables();
  if (!variables) return;
  if (timer) apply();
  await running;
  const operation = operations[operationSelect.selectedIndex];
  if (signal.reason === replacedWork) return;
  if (!operation || operation.type === 'subscription') return announce('Nothing was sent.');

  const { name, text } = operation;
  $('response-status').textContent = 'Waiting for the server…';
  note('response-note', null);
  const payload = { query: text, ...(name === null ? {} : { operationName: name }), ...variables };
  const outcome = await sendTo(target, payload, signal);
  if (signal.reason === replacedWork) return;
  if (outcome) return showResponse(outcome);
  $('response-status').textContent = 'Nothing was sent.';
  responseView.setText('');
}

function showResponse(outcome: Outcome): void {
  if (outcome.kind !== 'response') {
    const cancelled = outcome.kind === 'cancelled';
    $('response-status').textContent = cancelled ? 'Cancelled.' : outcome.title;
    note('response-note', cancelled ? 'The server may have received the request before you cancelled it.' : outcome.detail);
    responseView.setText('');
    return announce(cancelled ? 'Request cancelled.' : `${outcome.title}. ${outcome.detail}`);
  }
  const { status: code, statusText, milliseconds, text, bytes, body, truncated } = outcome;
  const errors = (body as { errors?: unknown } | null | undefined)?.errors;
  const count = Array.isArray(errors) ? errors.length : 0;
  const size = bytes < 1024 ? `${bytes} bytes` : `${(bytes / 1024).toFixed(1)} KB`;
  const summary = [
    `Status ${code}${statusText ? ` ${statusText}` : ''}`,
    ...(count ? [`${count} GraphQL error${count > 1 ? 's' : ''}`] : []),
    `${Math.round(milliseconds)} ms`,
    size,
  ].join(' · ');
  $('response-status').textContent = summary;
  note(
    'response-note',
    truncated
      ? 'The response is larger than this page reads. Only the first part is shown.'
      : body === undefined
        ? 'The response is not JSON. It is shown as plain text.'
        : null,
  );
  responseView.setText(body === undefined ? text : indentJson(text));
  announce(`Response received. ${summary}`);
}

/** Indents valid JSON without changing numbers that JavaScript would round. */
function indentJson(text: string): string {
  if (text.length > 2_000_000) return text;
  try {
    return indentExactly(text);
  } catch {
    // Nested too deeply to walk through.
    return text;
  }
}

function indentExactly(text: string): string {
  const raw = (JSON as { rawJSON?: (source: string) => unknown }).rawJSON;
  const exact = (_: string, value: unknown, context?: { source?: string }) =>
    typeof value === 'number' && raw && context?.source && String(value) !== context.source ? raw(context.source) : value;
  return JSON.stringify(JSON.parse(text, exact), null, 2);
}

/** Puts [sdl] in the schema editor, asking first when that would lose own text. */
async function takeSchema(sdl: string): Promise<boolean> {
  const current = editors.schema.text();
  const own = current.trim() !== '' && !examples.some(({ work }) => work.schema === current);
  if (own) {
    const choice = await ask('Replace your schema?', ['The schema in the editor will be replaced.'], [{ label: 'Replace', value: 'replace' }]);
    // Other work may have arrived while the question was open.
    if (choice !== 'replace' || editors.schema.text() !== current) return false;
  }
  editors.schema.setText(sdl);
  selectInput('tab-schema');
  changed();
  return true;
}

async function loadSchema(signal: AbortSignal): Promise<void> {
  const target = readTarget();
  if (!target) return;
  const say = (text: string) => {
    if (signal.reason === replacedWork) return;
    note('schema-note', text);
    announce(text);
  };
  note('schema-note', null);
  try {
    const { query, olderQuery } = await askGenerator({ introspectionQuery: true });
    const operationName = 'IntrospectionQuery';
    // An older server refuses the whole query for a field that it does not know.
    const outcome = await sendTo(target, { query, operationName }, signal, (first) =>
      first.kind === 'response' && describeSchemaFailure(first) && (first.body as { errors?: unknown } | null | undefined)?.errors
        ? { query: olderQuery, operationName }
        : undefined);
    if (!outcome) return;
    const failure = describeSchemaFailure(outcome);
    if (failure || outcome.kind !== 'response') return say(`${failure?.title}. ${failure?.detail}`);
    const { sdl } = await askGenerator({ introspection: outcome.text });
    if (signal.aborted) return say('Loading was cancelled. The schema was not changed.');
    if (sdl === null) return say('The answer could not be read as a schema.');
    say((await takeSchema(sdl)) ? 'Schema loaded. It is in the Schema tab.' : 'The schema was not changed.');
  } catch (error) {
    if (!(error instanceof GeneratorStopped)) throw error;
    say(error.message);
  }
}

const maxFileSize = 20 * 1024 * 1024;

async function openFile(file: File): Promise<void> {
  const fail = (text: string) => {
    note('file-problem', text);
    announce(text);
  };
  note('file-problem', null);
  if (file.size > maxFileSize) return fail('This file is over 20 MB, which is too large for this page.');
  const before = workNumber;
  try {
    const text = await file.text();
    const json = /\.json$/i.test(file.name) || text.trimStart().startsWith('{');
    const sdl = json ? (await askGenerator({ introspection: text })).sdl : text;
    // Reset, an example or a link came in between.
    if (before !== workNumber) return;
    if (sdl === null) return fail('This JSON file is not a GraphQL introspection result.');
    if (await takeSchema(sdl)) announce(`${file.name} opened.`);
  } catch (error) {
    fail(error instanceof GeneratorStopped ? error.message : 'The browser could not read this file.');
  }
}

// --- Share links ------------------------------------------------------------

const shareDialog = $<HTMLDialogElement>('share-dialog');
const shareVariables = $<HTMLInputElement>('share-variables');
const shareEndpoint = $<HTMLInputElement>('share-endpoint');
const shareLink = $<HTMLInputElement>('share-link');

let shareRun = 0;

async function showShareLink(): Promise<void> {
  // Until the new link is ready, the old one could hold what was just unticked.
  const run = ++shareRun;
  shareLink.value = '';
  $<HTMLButtonElement>('share-copy').disabled = true;
  const { schema, operations: documents, fragments, options: chosen, variables, endpoint: address } = collect();
  const shared: Shared = {
    schema,
    operations: documents,
    fragments,
    options: chosen,
    ...(shareVariables.checked ? { variables } : {}),
    ...(shareEndpoint.checked ? { endpoint: address } : {}),
  };
  const hash = await encodeShare(shared);
  if (run !== shareRun) return;
  const tooLong = hash.length > maxLinkLength;
  shareLink.value = tooLong ? '' : `${location.origin}${location.pathname}#${hash}`;
  $<HTMLButtonElement>('share-copy').disabled = tooLong;
  $('share-copied').textContent = '';
  note(
    'share-warning',
    tooLong
      ? 'This version is too large for a link. Shorten the schema to the types you use, or send the files themselves.'
      : shareEndpoint.checked && URL.canParse(address) && new URL(address).search
        ? 'The address has a part after "?". Check that it holds no key or token.'
        : null,
  );
}

function closeNotice(): void {
  const focused = $('notice').contains(document.activeElement);
  $('notice').hidden = true;
  if (focused) exampleSelect.focus();
}

/** Shows [lines], and the choice between the shared and the own version while that is open. */
function showNotice(lines: string[]): void {
  const own = ownWork;
  const settle = (action: () => void) => () => {
    ownWork = null;
    closeNotice();
    action();
  };
  const all = own
    ? [...lines, 'Your own work is still saved. Keep this version replaces it; until you choose, changes here are not saved.']
    : lines;
  $('notice-text').replaceChildren(...all.map((line) => h('p', {}, line)));
  $('notice-actions').replaceChildren(
    ...(own
      ? [
          button('Keep this version', settle(() => {
            unsaved = true;
            keep();
          })),
          button('Back to my work', settle(() => setWork(own, true))),
        ]
      : [button('Close', closeNotice)]),
  );
  $('notice').hidden = false;
  announce(all.join(' '));
}

/** Opens the share link in the address bar. False when there is none. [notes] join its notice. */
async function openLink(own: Work | null, notes: string[] = []): Promise<boolean> {
  let shared: Shared | null;
  try {
    shared = await decodeShare(location.hash);
  } catch (error) {
    history.replaceState(null, '', location.pathname + location.search);
    showNotice([(error as Error).message, ...notes]);
    return false;
  }
  if (!shared) return false;
  history.replaceState(null, '', location.pathname + location.search);

  const address = webAddress(shared.endpoint ?? '');
  keep();
  ownWork = own && !matchingExample(own) ? own : null;
  const { options, refused } = keepShaped(shared.options);
  // As the browser reads it: a look-alike letter shows up as xn--….
  setWork({ ...shared, options, variables: shared.variables ?? '', endpoint: address?.href ?? '', linkHost: address?.hostname }, true);

  const lines = ['This version came from a shared link.'];
  if (address) lines.push(`It includes the server address ${address.href}. Nothing has been sent there.`);
  showNotice([...lines, ...refused, ...notes]);
  return true;
}

// --- Wiring -----------------------------------------------------------------

for (const input of optionInputs) {
  input.addEventListener('input', () => {
    const value = input instanceof HTMLInputElement && input.type === 'checkbox' ? input.checked : input.value;
    Object.assign(options, { [input.dataset.option!]: value });
    input.setAttribute('aria-invalid', String(!input.validity.valid));
    changed();
  });
}
$('add-scalar').addEventListener('click', () => addScalar(options.scalars, '', changed).querySelector('input')!.focus());

exampleSelect.addEventListener('change', async () => {
  const sample = examples.find(({ id }) => id === exampleSelect.value)!;
  const current = matchingExample(collect());
  const lines = ['Your files, options, variables and server address will be replaced by the example.'];
  if (!current && (await ask('Replace your version?', lines, [{ label: 'Replace', value: 'replace' }])) !== 'replace') {
    exampleSelect.value = '';
    return;
  }
  // An example's address was not typed either, so headers need a confirmation.
  setWork({ ...sample.work, linkHost: webAddress(sample.work.endpoint)?.hostname }, true);
});

$('reset').addEventListener('click', async () => {
  const lines = ['This removes your files, options, variables, address and headers, also from this browser’s storage.'];
  if ((await ask('Reset the playground?', lines, [{ label: 'Reset', value: 'reset' }])) !== 'reset') return;
  clearAll();
  headers.length = 0;
  showHeaders(headers, headersChanged);
  remember.checked = false;
  ownWork = null;
  closeNotice();
  setWork(examples[0].work, false);
  announce('The playground was reset.');
});

for (const [id, value] of [['readable', true], ['exact', false]] as const) {
  $(id).addEventListener('click', () => {
    readable = value;
    $('readable').setAttribute('aria-pressed', String(readable));
    $('exact').setAttribute('aria-pressed', String(!readable));
    showDart();
  });
}
$('copy-dart').addEventListener('click', () => void copy(output!.content, 'Generated Dart'));
$('copy-yaml').addEventListener('click', () => void copy(projectFiles(collect()).buildYaml, 'build.yaml'));
$('download').addEventListener('click', () => {
  const url = URL.createObjectURL(new Blob([output!.content], { type: 'text/plain' }));
  h('a', { href: url, download: fileName(output!.path) }).click();
  setTimeout(() => URL.revokeObjectURL(url), 10_000);
});

function headersChanged(): void {
  if (remember.checked && !saveHeaders(headers)) warn('The headers could not be stored.');
}
remember.checked = loadHeaders() !== null;
remember.addEventListener('change', () => (remember.checked ? headersChanged() : forgetHeaders()));
showHeaders(headers, headersChanged);
$('add-header').addEventListener('click', () => addHeader(headers, headersChanged));

endpoint.addEventListener('input', () => changed(false));
endpoint.addEventListener('change', () => {
  const checked = checkEndpoint(endpoint.value);
  note('endpoint-note', !endpoint.value.trim() ? null : 'problem' in checked ? checked.problem : checked.warning);
});
operationSelect.addEventListener('change', () => {
  chosen = operations[operationSelect.selectedIndex];
  showRunState();
});
runButton.addEventListener('click', () => void onRequest(runButton, runOperation));
loadButton.addEventListener('click', () => void onRequest(loadButton, loadSchema));
cancelButton.addEventListener('click', () => request?.abort());

const filePicker = $<HTMLInputElement>('file');
$('open-file').addEventListener('click', () => filePicker.click());
filePicker.addEventListener('change', async () => {
  const [file] = filePicker.files!;
  if (file) await openFile(file);
  // Lets the same file be opened again after a change.
  filePicker.value = '';
});

$('share').addEventListener('click', () => {
  shareVariables.checked = false;
  shareEndpoint.checked = false;
  shareDialog.showModal();
  void showShareLink();
});
shareVariables.addEventListener('change', () => void showShareLink());
shareEndpoint.addEventListener('change', () => void showShareLink());
$('share-close').addEventListener('click', () => shareDialog.close());
$('share-copy').addEventListener('click', async () => {
  shareLink.select();
  const copied = await navigator.clipboard.writeText(shareLink.value).then(() => true, () => false);
  $('share-copied').textContent = copied ? 'Link copied.' : 'The browser did not allow copying. The link is selected: copy it yourself.';
});

addEventListener('hashchange', () => void openLink(ownWork ?? collect()));

selectInput('tab-operations');
selectOutput('tab-dart');
const loaded = loadWork();
// Saved work is as untrusted as a link: other code on this site can write it.
const checked = loaded && keepShaped(loaded.options);
const saved = loaded && { ...loaded, options: checked!.options };
const notes = checked?.refused.length ? ['Some saved options were not restored.', ...checked.refused] : [];
if (!(await openLink(saved, notes))) {
  setWork(saved ?? examples[0].work, false);
  if (notes.length && $('notice').hidden) showNotice(notes);
}
