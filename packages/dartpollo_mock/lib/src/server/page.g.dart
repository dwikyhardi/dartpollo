// Made by tool/embed_page.dart from the files in control/. Do not edit.

/// The files of the control page: their type and text by name.
const controlPage = <String, (String, String)>{
  '': (
    'text/html; charset=utf-8',
    r'''
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="color-scheme" content="dark">
<title>Mock server control</title>
<link rel="icon" href="data:,">
<link rel="stylesheet" href="page.css">
<script type="module" src="page.js"></script>
</head>
<body>
<a class="skip" href="#main">Skip to content</a>
<header>
  <p class="name">Dartpollo <span>mock server</span></p>
  <p class="address"><span id="address-label">GraphQL address</span> <code id="address" aria-labelledby="address-label"></code> <button type="button" id="copy">Copy</button></p>
</header>
<nav aria-label="Sections">
  <a href="#failures">Failures</a>
  <a href="#data">Data</a>
  <a href="#requests">Requests</a>
  <a href="#mutations">Mutations</a>
</nav>
<main id="main" tabindex="-1">
  <h1>Mock server control</h1>
  <p id="status" role="status"></p>
  <noscript><p>This page needs JavaScript.</p></noscript>

  <form id="login" hidden>
    <p>This server can be reached by others, so its control page has a password. It is kept until you close this tab.</p>
    <div class="row">
      <label>Password <input id="password" type="password" autocomplete="current-password" required></label>
      <button type="submit" class="primary">Open</button>
    </div>
  </form>

  <div id="content" hidden>
    <p id="notice" hidden></p>

    <section id="failures" aria-labelledby="failures-title">
      <div class="title">
        <h2 id="failures-title">Failures</h2>
        <button type="button" id="reset-failures" data-owner>Back to the settings file</button>
      </div>
      <p>Make answers slow, wrong or empty. A change works for the next request.</p>
      <ul id="failure-list" class="plain"></ul>
      <form id="failure-form" data-owner>
        <h3>Add a failure</h3>
        <div class="row">
          <label>What happens
            <select id="effect">
              <option value="delay">Slow answer</option>
              <option value="error">GraphQL error</option>
              <option value="status">HTTP error</option>
              <option value="empty">Empty lists</option>
              <option value="null">Null</option>
              <option value="timeout">No answer</option>
            </select>
          </label>
          <label id="value-field"><span id="value-label">Time</span>
            <input id="value" value="2s" required>
          </label>
          <label>Operation <input id="operation" list="operations" placeholder="All" autocomplete="off" spellcheck="false"></label>
          <label>Field <input id="field" placeholder="User.email" autocomplete="off" spellcheck="false" aria-describedby="field-hint"></label>
          <label>Share of requests in %
            <input id="chance" type="number" min="1" max="100" value="100" required>
          </label>
          <button type="submit" class="primary">Add</button>
        </div>
        <p id="field-hint" class="hint">Leave the field empty for the whole operation. An error on one field keeps the other data.</p>
        <datalist id="operations"></datalist>
      </form>
    </section>

    <section id="data" aria-labelledby="data-title">
      <div class="title">
        <h2 id="data-title">Data</h2>
        <button type="button" id="reset-data" data-data>Reset all data</button>
      </div>
      <p id="changes"></p>
      <div class="row">
        <label>Type <select id="type"></select></label>
        <label>Search <input id="search" type="search" autocomplete="off"></label>
        <button type="button" id="create" data-data>New object</button>
      </div>
      <div class="scroll" tabindex="0" role="region" aria-label="Objects">
        <table>
          <thead><tr><th scope="col">ID</th><th scope="col">Text</th><th scope="col">State</th><th scope="col"><span class="hidden">Open</span></th></tr></thead>
          <tbody id="objects"></tbody>
        </table>
      </div>
      <div class="row pages">
        <button type="button" id="previous">Previous</button>
        <span id="page"></span>
        <button type="button" id="next">Next</button>
      </div>
      <div id="deleted" hidden>
        <h3>Deleted</h3>
        <ul class="plain" id="deleted-list"></ul>
      </div>
    </section>

    <section id="requests" aria-labelledby="requests-title">
      <div class="title">
        <h2 id="requests-title">Recent requests</h2>
        <button type="button" id="clear-requests" data-data>Clear</button>
      </div>
      <label class="check"><input type="checkbox" id="live" checked> Update every 2 seconds</label>
      <p class="hint" id="variables-hint">Header values and variables are not kept, because they can hold real tokens.</p>
      <div class="scroll" tabindex="0" role="region" aria-label="Requests">
        <table>
          <thead><tr><th scope="col">Time</th><th scope="col">Operation</th><th scope="col">Result</th><th scope="col">Duration</th><th scope="col">Failures</th></tr></thead>
          <tbody id="request-list"></tbody>
        </table>
      </div>
    </section>

    <section id="mutations" aria-labelledby="mutations-title">
      <h2 id="mutations-title">Mutations</h2>
      <p id="mutations-text"></p>
      <div class="scroll" tabindex="0" role="region" aria-label="Mutations">
        <table>
          <thead><tr><th scope="col">Name</th><th scope="col">Recognised</th><th scope="col">What it does</th></tr></thead>
          <tbody id="mutation-list"></tbody>
        </table>
      </div>
      <p id="scalars" hidden></p>
    </section>
  </div>
</main>

<dialog id="editor" aria-labelledby="editor-title">
  <form id="editor-form">
    <h2 id="editor-title"></h2>
    <label for="values">Values as JSON</label>
    <textarea id="values" rows="16" spellcheck="false" aria-describedby="editor-hint editor-error"></textarea>
    <p class="hint" id="editor-hint">A field that returns another object holds its ID.</p>
    <p id="editor-error" role="alert"></p>
    <details>
      <summary>Types of the fields</summary>
      <dl id="field-types"></dl>
    </details>
    <div class="row">
      <button type="submit" class="primary" data-data>Save</button>
      <button type="button" id="restore" data-data>Undo all changes</button>
      <button type="button" id="delete" data-data>Delete</button>
      <button type="button" id="close">Close</button>
    </div>
  </form>
</dialog>
</body>
</html>
''',
  ),
  'page.css': (
    'text/css; charset=utf-8',
    r'''
:root {
  color-scheme: dark;
  --canvas: #191a1c;
  --header: #232529;
  --raised: #2d3035;
  --text: #ced0d6;
  --secondary: #9da0a8;
  --line: #34363b;
  --line-strong: #45484f;
  --blue: #83acfc;
  --green: #73bd79;
  --red: #f88a94;
  --mono: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace;
}
* { box-sizing: border-box; }
html { scroll-padding-top: 8rem; }
body {
  margin: 0;
  background: var(--canvas);
  color: var(--text);
  font: 16px/1.5 system-ui, sans-serif;
}
[hidden] { display: none !important; }
:focus-visible { outline: 2px solid var(--blue); outline-offset: 2px; }
main:focus { outline: none; }
.skip {
  position: absolute;
  left: 1rem;
  top: -4rem;
  z-index: 3;
  padding: .6rem 1rem;
  background: var(--raised);
  color: var(--text);
}
.skip:focus { top: .5rem; }
.hidden {
  position: absolute;
  width: 1px;
  height: 1px;
  overflow: hidden;
  clip-path: inset(50%);
}
header {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: .25rem 1.5rem;
  padding: .5rem 1.25rem;
  background: var(--header);
  border-bottom: 1px solid var(--line);
}
header p { margin: 0; }
.name { font-weight: 600; }
.name span, .address span { color: var(--secondary); font-weight: 400; }
.address { display: flex; flex-wrap: wrap; align-items: center; gap: .5rem; }
nav {
  position: sticky;
  top: 0;
  z-index: 2;
  display: flex;
  overflow-x: auto;
  padding: 0 .5rem;
  background: var(--header);
  border-bottom: 1px solid var(--line-strong);
}
nav a {
  display: inline-flex;
  align-items: center;
  min-height: 44px;
  padding: 0 .75rem;
  color: var(--text);
  text-decoration: none;
}
nav a:hover { background: var(--raised); }
nav a:focus-visible { outline-offset: -2px; }
main { max-width: 68rem; margin: 0 auto; padding: 1rem 1.25rem 4rem; }
h1 { font-size: 1.5rem; margin: .5rem 0; }
h2 { font-size: 1.2rem; margin: 0; }
h3 { font-size: 1rem; margin: 0 0 .5rem; }
section { padding: 1.5rem 0; border-top: 1px solid var(--line); }
section > p { max-width: 70ch; color: var(--secondary); margin: .5rem 0 1rem; }
.title { display: flex; flex-wrap: wrap; align-items: center; justify-content: space-between; gap: .5rem; }
.row { display: flex; flex-wrap: wrap; align-items: flex-end; gap: .75rem; margin: .75rem 0; }
.pages { align-items: center; }
.hint { color: var(--secondary); font-size: .9rem; margin: .5rem 0; }
#status { min-height: 1.5rem; margin: 0 0 .5rem; color: var(--green); }
#status.bad, #editor-error { color: var(--red); }
#notice { padding: .75rem 1rem; border: 1px solid var(--line-strong); border-radius: 5px; }
label { display: inline-flex; flex-direction: column; gap: .25rem; font-size: .9rem; color: var(--secondary); }
label.check { flex-direction: row; align-items: center; min-height: 44px; gap: .6rem; color: var(--text); font-size: 1rem; }
input, select, textarea, button { font: inherit; color: var(--text); border-radius: 5px; }
input, select, textarea {
  min-height: 44px;
  max-width: 100%;
  padding: .4rem .6rem;
  background: var(--canvas);
  border: 1px solid #7b7f88;
}
::placeholder { color: #9498a1; opacity: 1; }
input[type="checkbox"] { width: 22px; height: 22px; min-height: 0; flex: none; margin: 0; accent-color: var(--blue); }
textarea { width: 100%; font: 14px/1.5 var(--mono); tab-size: 2; }
#chance { width: 9rem; }
button {
  min-height: 44px;
  padding: .4rem .9rem;
  background: var(--raised);
  border: 1px solid var(--line-strong);
  white-space: nowrap;
  cursor: pointer;
}
button:hover:not(:disabled) { border-color: var(--blue); }
button:disabled { opacity: .55; cursor: default; }
button.primary { background: #83acfc; border-color: #83acfc; color: #14161a; font-weight: 600; }
code, td.mono { font-family: var(--mono); font-size: .9rem; }
code { overflow-wrap: anywhere; }
ul.plain { list-style: none; margin: 0 0 1rem; padding: 0; }
ul.plain li {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: .25rem 1rem;
  padding: .25rem 0;
  border-bottom: 1px solid var(--line);
}
ul.plain li > :first-child { flex: 1 1 20rem; }
/* Narrow screens scroll the table, not the page. Positioned, so that hidden
   texts inside it cannot widen the page. */
.scroll { position: relative; overflow-x: auto; }
table { width: 100%; border-collapse: collapse; }
th, td { padding: .5rem .75rem .5rem 0; text-align: left; vertical-align: top; border-bottom: 1px solid var(--line); }
th { font-weight: 600; color: var(--secondary); font-size: .9rem; white-space: nowrap; }
td { overflow-wrap: anywhere; }
td.mono, td.whole { white-space: nowrap; }
td:last-child button { min-height: 44px; }
.good { color: var(--green); }
.bad { color: var(--red); }
dialog {
  width: min(46rem, calc(100vw - 2rem));
  max-height: calc(100vh - 2rem);
  padding: 1.25rem;
  background: var(--header);
  color: var(--text);
  border: 1px solid var(--line-strong);
  border-radius: 7px;
}
dialog::backdrop { background: rgb(0 0 0 / .6); }
dialog label { display: block; margin: .75rem 0 .25rem; }
summary { min-height: 44px; display: list-item; padding: .6rem 0; cursor: pointer; }
dl { display: grid; grid-template-columns: max-content 1fr; gap: .15rem 1rem; margin: 0 0 1rem; font: 14px/1.5 var(--mono); }
dt { color: var(--secondary); }
dd { margin: 0; }
@media (prefers-reduced-motion: no-preference) { html { scroll-behavior: smooth; } }
@media (max-width: 40rem) {
  main { padding: .75rem 1rem 3rem; }
  .row label { flex: 1 1 100%; }
  #chance { width: 100%; }
}
''',
  ),
  'page.js': (
    'text/javascript; charset=utf-8',
    r'''
// The control page of dartpollo_mock. Plain DOM code without a framework.
// All values from the server are added as text, never as HTML.

const $ = (id) => document.getElementById(id);
const tokenKey = 'dartpollo-mock-token';
const pageSize = 25;

let state = null;
let offset = 0;
let open = null;

function el(tag, options = {}, ...children) {
  const node = document.createElement(tag);
  const { on, aria, ...rest } = options;
  Object.assign(node, rest);
  for (const [name, value] of Object.entries(aria ?? {})) node.setAttribute(`aria-${name}`, value);
  for (const [name, handler] of Object.entries(on ?? {})) node.addEventListener(name, handler);
  node.append(...children.filter((child) => child !== null));
  return node;
}

class Failed extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

async function call(method, path, body) {
  const headers = {};
  const token = sessionStorage.getItem(tokenKey);
  if (token) headers.authorization = `Bearer ${token}`;
  if (body) headers['content-type'] = 'application/json';
  let response;
  try {
    response = await fetch(`api/${path}`, { method, headers, body: body && JSON.stringify(body) });
  } catch {
    throw new Failed(0, 'The server does not answer. Is it still running?');
  }
  const json = await response.json().catch(() => ({}));
  if (!response.ok) throw new Failed(response.status, json.errors?.[0]?.message ?? `HTTP ${response.status}`);
  return json;
}

function say(text, isBad = false) {
  $('status').textContent = text;
  $('status').classList.toggle('bad', isBad);
}

// Runs one action and shows how it went.
async function act(work, done) {
  try {
    await work();
    if (done) say(done);
    return true;
  } catch (error) {
    if (error.status === 401) askPassword(error.message);
    else say(error.message, true);
    return false;
  }
}

function askPassword(message) {
  const hadToken = sessionStorage.getItem(tokenKey) !== null;
  sessionStorage.removeItem(tokenKey);
  $('content').hidden = true;
  $('login').hidden = false;
  say(hadToken ? message : '', hadToken);
  $('password').focus();
}

// --- State ------------------------------------------------------------------

async function loadState() {
  state = await call('GET', 'state');
  $('login').hidden = true;
  $('content').hidden = false;
  $('address').textContent = new URL(state.path, location.href).href;
  for (const node of document.querySelectorAll('[data-owner]')) node.hidden = !state.canChange;
  for (const node of document.querySelectorAll('[data-data]')) node.hidden = !state.canChangeData;
  $('notice').hidden = !state.demo;
  $('notice').textContent = state.canChangeData
    ? 'This is a demo. Your changes to the data are only visible to you.'
    : 'This is a demo. The data and settings cannot be changed.';
  showFailures(state.failures);
  showTypes();
  showMutations();
}

function showFailures(failures) {
  const list = $('failure-list');
  list.replaceChildren(
    ...failures.map((failure) => {
      const label = `${failure.name ? `${failure.name}: ` : ''}${failure.effect} for ${failure.target}${
        failure.chance < 1 ? `, ${Math.round(failure.chance * 100)} % of requests` : ''
      }`;
      const box = el('input', {
        type: 'checkbox',
        checked: failure.enabled,
        disabled: !state.canChange,
        on: {
          change: () => act(async () => {
            const { failures } = await call('PUT', 'failure', { index: failure.index, enabled: box.checked });
            state.failures = failures;
          }, `${label}: ${box.checked ? 'on' : 'off'}.`).then((ok) => { if (!ok) box.checked = !box.checked; }),
        },
      });
      const remove = state.canChange
        ? el('button', {
            type: 'button',
            textContent: 'Remove',
            aria: { label: `Remove ${label}` },
            on: {
              click: () => act(async () => {
                showFailures((await call('DELETE', 'failure', { index: failure.index })).failures);
                $('failures-title').tabIndex = -1;
                $('failures-title').focus();
              }, 'Failure removed.'),
            },
          })
        : null;
      return el('li', {}, el('label', { className: 'check' }, box, label), remove);
    }),
  );
  if (failures.length === 0) list.append(el('li', {}, el('span', { textContent: 'No failures. Every request is answered normally.' })));
}

const effects = {
  delay: ['Time', '2s'],
  error: ['Message', 'Something went wrong'],
  status: ['Status', '503'],
  timeout: ['Give up after', '10s'],
  empty: null,
  null: null,
};

function showEffect() {
  const effect = effects[$('effect').value];
  $('value-field').hidden = !effect;
  $('value').required = Boolean(effect);
  if (effect) [$('value-label').textContent, $('value').value] = effect;
}

function newFailure() {
  const effect = $('effect').value;
  const value = $('value').value.trim();
  const failure = {};
  if (effects[effect] === null) failure[effect] = true;
  else if (effect === 'status') failure.status = Number(value);
  else if (effect === 'error') failure.error = value;
  else failure[effect] = /^\d+$/.test(value) ? Number(value) : value;
  if ($('operation').value.trim()) failure.operation = $('operation').value.trim();
  if ($('field').value.trim()) failure.field = $('field').value.trim();
  const chance = Number($('chance').value);
  if (chance < 100) failure.chance = chance / 100;
  return failure;
}

// --- Data -------------------------------------------------------------------

function showTypes() {
  const select = $('type');
  const chosen = select.value;
  select.replaceChildren(
    ...state.types.map((type) => el('option', {
      value: type.name,
      textContent: `${type.name} (${type.count}${type.changed ? `, ${type.changed} changed` : ''})`,
    })),
  );
  if (state.types.some((type) => type.name === chosen)) select.value = chosen;
  const { changes } = state;
  $('changes').textContent = [
    'Objects are generated from the schema.',
    changes === 0 ? 'Nothing was changed.' : `${changes} ${changes === 1 ? 'object was' : 'objects were'} changed.`,
    state.remembers ? '' : 'Mutations are not remembered, as set in the settings.',
  ].join(' ');
}

async function loadObjects() {
  const type = $('type').value;
  if (!type) {
    $('objects').replaceChildren(el('tr', {}, el('td', { colSpan: 4, textContent: 'No type in this schema has an ID.' })));
    return;
  }
  const query = new URLSearchParams({ type, offset, search: $('search').value });
  const { total, objects, deleted } = await call('GET', `objects?${query}`);
  $('objects').replaceChildren(
    ...objects.map((object) => el('tr', {},
      el('td', { className: 'mono', textContent: object.id }),
      el('td', { textContent: object.label }),
      el('td', { className: 'whole', textContent: object.isNew ? 'New' : object.isChanged ? 'Changed' : 'Generated' }),
      el('td', {}, el('button', {
        type: 'button',
        textContent: state.canChangeData ? 'Edit' : 'View',
        aria: { label: `${state.canChangeData ? 'Edit' : 'View'} ${object.id}` },
        on: { click: () => act(async () => edit(await call('GET', `object?${new URLSearchParams({ type, id: object.id })}`))) },
      })),
    )),
  );
  if (objects.length === 0) $('objects').append(el('tr', {}, el('td', { colSpan: 4, textContent: 'Nothing found.' })));
  $('page').textContent = total === 0 ? '0 objects' : `${offset + 1} to ${offset + objects.length} of ${total}`;
  $('previous').disabled = offset === 0;
  $('next').disabled = offset + objects.length >= total;
  $('deleted').hidden = deleted.length === 0;
  $('deleted-list').replaceChildren(
    ...deleted.map((id) => el('li', {},
      el('code', { textContent: id }),
      state.canChangeData
        ? el('button', {
            type: 'button',
            textContent: 'Bring back',
            aria: { label: `Bring back ${id}` },
            on: { click: () => change('POST', 'object/restore', { type, id }, `${id} is back.`) },
          })
        : null,
    )),
  );
}

// Sends a change to the data, then shows the new data.
function change(method, path, body, done) {
  return act(async () => {
    await call(method, path, body);
    await refresh();
  }, done);
}

async function refresh() {
  await loadState();
  await loadObjects();
}

function edit(object) {
  open = object;
  $('editor-title').textContent = object.id ? `${object.type} ${object.id}` : `New ${object.type}`;
  $('values').value = JSON.stringify(object.values, null, 2);
  $('values').readOnly = !state.canChangeData;
  $('editor-error').textContent = '';
  $('delete').hidden = !object.id || !state.canChangeData;
  $('restore').hidden = !object.changed?.length || !state.canChangeData;
  $('field-types').replaceChildren(
    ...Object.entries(object.fields ?? {}).flatMap(([name, type]) => [
      el('dt', { textContent: name }),
      el('dd', { textContent: type }),
    ]),
  );
  $('editor').querySelector('details').hidden = !object.fields;
  if (!$('editor').open) $('editor').showModal();
}

async function save() {
  let values;
  try {
    values = JSON.parse($('values').value);
  } catch (error) {
    $('editor-error').textContent = `This is not valid JSON: ${error.message}`;
    return;
  }
  const { type, id } = open;
  try {
    const saved = id ? await call('PUT', 'object', { type, id, values }) : await call('POST', 'objects', { type, values });
    $('editor').close();
    await refresh();
    say(`${saved.type} ${saved.id} was saved.`);
  } catch (error) {
    $('editor-error').textContent = error.message;
  }
}

// --- Requests and mutations --------------------------------------------------

async function loadRequests() {
  const { requests } = await call('GET', 'requests');
  $('request-list').replaceChildren(
    ...requests.map((request) => {
      const isGood = request.errorCount === 0 && request.status >= 200 && request.status < 300;
      const result = [
        request.status === 0 ? 'No answer' : `HTTP ${request.status}`,
        request.errorCount ? `${request.errorCount} ${request.errorCount === 1 ? 'error' : 'errors'}` : '',
        ...request.errors,
      ].filter(Boolean).join(', ');
      const name = request.operation ?? `(${request.fields.join(', ') || 'not readable'})`;
      return el('tr', {},
        el('td', { className: 'mono', textContent: new Date(request.time).toLocaleTimeString() }),
        el('td', {}, `${request.type ?? ''} ${name}`,
          request.variables && Object.keys(request.variables).length
            ? el('div', {}, el('code', { textContent: JSON.stringify(request.variables) }))
            : null),
        el('td', { className: isGood ? 'good' : 'bad', textContent: result }),
        el('td', { className: 'mono', textContent: `${request.milliseconds} ms` }),
        el('td', { textContent: request.failures.join('; ') || 'None' }),
      );
    }),
  );
  if (requests.length === 0) $('request-list').append(el('tr', {}, el('td', { colSpan: 5, textContent: 'No requests yet.' })));
  $('variables-hint').hidden = requests.some((request) => request.variables);
  const names = new Set(requests.map((request) => request.operation).filter(Boolean));
  $('operations').replaceChildren(...[...names].map((name) => el('option', { value: name })));
}

function showMutations() {
  const { mutations, scalarsWithoutRule } = state;
  const unclear = mutations.filter((mutation) => !mutation.recognised).length;
  $('mutations-text').textContent = mutations.length === 0
    ? 'This schema has no mutations.'
    : unclear === 0
      ? 'All mutations change the data as their names say.'
      : `${unclear} of ${mutations.length} were not recognised. They answer, but change nothing. Describe them under "mutations" in the settings file.`;
  $('mutation-list').replaceChildren(
    ...[...mutations].sort((a, b) => a.recognised - b.recognised).map((mutation) => el('tr', {},
      el('td', { className: 'mono', textContent: mutation.name }),
      el('td', { textContent: mutation.recognised ? 'Yes' : 'No' }),
      el('td', { textContent: mutation.description }),
    )),
  );
  $('scalars').hidden = scalarsWithoutRule.length === 0;
  $('scalars').textContent = `Custom scalars without a rule: ${scalarsWithoutRule.join(', ')}. Their fields return an error. Add a rule under "scalars" in the settings file.`;
}

// --- Events -----------------------------------------------------------------

async function start() {
  await act(async () => {
    await loadState();
    await Promise.all([loadObjects(), loadRequests()]);
  });
}

$('login').addEventListener('submit', (event) => {
  event.preventDefault();
  sessionStorage.setItem(tokenKey, $('password').value);
  $('password').value = '';
  say('');
  start();
});
$('copy').addEventListener('click', () => act(() => navigator.clipboard.writeText($('address').textContent), 'Address copied.'));
$('effect').addEventListener('change', showEffect);
$('failure-form').addEventListener('submit', (event) => {
  event.preventDefault();
  act(async () => {
    const { failures } = await call('POST', 'failures', newFailure());
    state.failures = failures;
    showFailures(failures);
  }, 'Failure added. It is on.');
});
$('reset-failures').addEventListener('click', () => change('POST', 'reset', { what: 'failures' }, 'Failures are as in the settings file.'));
$('reset-data').addEventListener('click', () => {
  if (confirm('Forget all changes to the data?')) change('POST', 'reset', { what: 'data' }, 'The data is as generated again.');
});
$('clear-requests').addEventListener('click', () => act(async () => {
  await call('POST', 'reset', { what: 'requests' });
  await loadRequests();
}, 'Requests cleared.'));
$('type').addEventListener('change', () => { offset = 0; act(loadObjects); });
$('search').addEventListener('input', () => { offset = 0; act(loadObjects); });
$('previous').addEventListener('click', () => { offset = Math.max(0, offset - pageSize); act(loadObjects); });
$('next').addEventListener('click', () => { offset += pageSize; act(loadObjects); });
$('create').addEventListener('click', () => { if ($('type').value) edit({ type: $('type').value, values: {} }); });
$('editor-form').addEventListener('submit', (event) => { event.preventDefault(); save(); });
$('close').addEventListener('click', () => $('editor').close());
$('delete').addEventListener('click', async () => {
  const { type, id } = open;
  $('editor').close();
  await change('DELETE', 'object', { type, id }, `${id} was deleted.`);
});
$('restore').addEventListener('click', async () => {
  const { type, id } = open;
  $('editor').close();
  await change('POST', 'object/restore', { type, id }, `${id} is as generated again.`);
});
setInterval(() => {
  if ($('live').checked && !document.hidden && !$('content').hidden) loadRequests().catch(() => {});
}, 2000);

start();
''',
  ),
};
