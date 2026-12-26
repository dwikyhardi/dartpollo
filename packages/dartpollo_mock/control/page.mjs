// The control page of dartpollo_mock. Plain DOM code without a framework.
// All values from the server are added as text, never as HTML.

const $ = (id) => document.getElementById(id);
const pageSize = 25;

let state = null;
let offset = 0;
let loads = 0;
let open = null;
let down = false;
let busy = false;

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
  const headers = body ? { 'content-type': 'application/json' } : {};
  let response;
  try {
    response = await fetch(`api/${path}`, { method, headers, body: body && JSON.stringify(body) });
  } catch {
    throw new Failed(0, 'The mock server is not running. Start it again, then reload this page.');
  }
  const json = await response.json().catch(() => ({}));
  if (!response.ok) {
    throw new Failed(
      response.status,
      json.errors?.[0]?.message ?? `The mock server answered with error ${response.status}. Reload this page and try again.`,
    );
  }
  return json;
}

// Writes only changes, so that screen readers do not hear the same text on every poll.
function say(text, isBad = false) {
  if ($('status').textContent !== text) $('status').textContent = text;
  $('status').classList.toggle('bad', isBad);
}

// Runs one action and shows how it went.
async function act(work, done) {
  try {
    await work();
    if (done) say(done);
    return true;
  } catch (error) {
    say(error.message, true);
    return false;
  }
}

// --- State ------------------------------------------------------------------

async function loadState() {
  state = await call('GET', 'state');
  await show();
}

// Shows the whole page for the current state: the schema screen while there
// is no schema, else the sections.
async function show() {
  showAddresses();
  showProblem();
  showSaving();
  const setup = state.needsSchema;
  $('setup').hidden = !setup;
  $('content').hidden = setup;
  $('sections').hidden = setup;
  $('title').textContent = setup ? 'Add your schema' : 'Mock server control';
  $('folder').textContent = state.folder;
  if (setup) return;
  showFailures(state.failures);
  showTypes();
  showMutations();
  await loadObjects();
}

// What decides the sections: a new schema needs them shown again.
const schemaOf = (state) => (state.needsSchema
  ? ''
  : JSON.stringify([state.schema, state.types.map((type) => type.name), state.mutations.map((mutation) => mutation.name)]));

// Reads the state every second while there is no schema, else every 2 seconds.
// It only updates the addresses, the schema problem and a changed list of
// failures, so that keyboard focus stays where it is, unless the schema changed.
async function watch() {
  if (!document.hidden) {
    try {
      const was = state;
      const next = await call('GET', 'state');
      if (down) say('');
      down = false;
      state = next;
      const changed = !was || schemaOf(was) !== schemaOf(next);
      if (changed) {
        await show();
        if (was?.needsSchema && !next.needsSchema) {
          say('The schema is ready. Your app can use the address at the top.');
          $('title').focus();
        }
      } else {
        showAddresses();
        showProblem();
        showSaving();
        if (JSON.stringify(was.failures) !== JSON.stringify(next.failures)) showFailures(next.failures);
      }
      if (!next.needsSchema && (changed || $('live').checked)) await loadRequests();
    } catch (error) {
      down = error.status === 0;
      say(error.message, true);
    }
  }
  setTimeout(watch, state?.needsSchema ? 1000 : 2000);
}

// Offers to add a schema only when the mock server would use the file, and
// else says where the file must be.
function showSaving() {
  const why = state.canSave ? '' : state.whyCannotSave ?? '';
  $('drop').hidden = !state.canSave;
  $('fetch-form').hidden = !state.canSave;
  if ($('cannot-save').textContent !== why) $('cannot-save').textContent = why;
  $('cannot-save').hidden = !why;
}

function showProblem() {
  const problem = state.schemaProblem;
  const text = !problem
    ? ''
    : state.needsSchema
      // The notice below the lead says what to do.
      ? `The schema cannot be used yet: ${problem}`
      : `The schema or the settings file has a mistake: ${problem} The last working schema keeps running. Fix the file and save it, and the mock server switches to it by itself.`;
  if ($('problem').textContent !== text) $('problem').textContent = text;
  $('problem').hidden = !text;
}

// --- Addresses --------------------------------------------------------------

function showAddresses() {
  if ($('address').textContent !== state.address) $('address').textContent = state.address;
  $('copy').setAttribute('aria-label', `Copy address ${state.address}`);
  const emulator = new URL(state.address);
  emulator.hostname = '10.0.2.2';
  const rows = [
    ['Android emulator', emulator.href],
    ...state.networkAddresses.map((address) => ['On a phone on the same Wi-Fi', address]),
  ];
  const list = $('addresses');
  const shown = [...list.children].slice(1).map((row) => row.querySelector('code').textContent);
  if (JSON.stringify(shown) !== JSON.stringify(rows.map(([, address]) => address))) {
    list.replaceChildren(
      list.firstElementChild,
      ...rows.map(([label, address]) => {
        const code = el('code', { textContent: address });
        return el('li', {},
          el('span', { textContent: label }), ' ', code, ' ',
          el('button', {
            type: 'button',
            textContent: 'Copy address',
            aria: { label: `Copy address ${address}` },
            on: { click: (event) => copy(code, event.currentTarget) },
          }),
        );
      }),
    );
  }
  $('lan-warning').hidden = !state.lan;
}

async function copy(code, button) {
  try {
    if (!navigator.clipboard) throw new Error('No clipboard');
    await navigator.clipboard.writeText(code.textContent);
    button.textContent = 'Copied';
    $('copy-status').textContent = `Copied ${code.textContent}`;
    setTimeout(() => {
      button.textContent = 'Copy address';
      if ($('copy-status').textContent === `Copied ${code.textContent}`) $('copy-status').textContent = '';
    }, 2000);
  } catch {
    getSelection().selectAllChildren(code);
    $('copy-status').textContent = 'The address is selected. Press Ctrl+C (⌘C on a Mac) to copy it.';
  }
}

// --- Schema -----------------------------------------------------------------

// Sends a schema to the server. The poll in watch() shows the page once the
// server uses it.
async function addSchema(path, body, working) {
  if (busy) return;
  busy = true;
  $('choose').disabled = true;
  $('fetch').disabled = true;
  say(working);
  try {
    const { saved } = await call('POST', path, body);
    say(`Saved as ${saved}. Starting with it…`);
  } catch (error) {
    // The server's messages say what to do next. On 409 a schema is in use
    // already, and the poll shows the page.
    say(error.message, true);
  } finally {
    busy = false;
    $('choose').disabled = false;
    $('fetch').disabled = false;
  }
}

async function addFile(file) {
  if (!file) return;
  if (!/\.(graphqls?|gql|json)$/i.test(file.name)) {
    say(`${file.name} is not a schema file. Choose a .graphql, .graphqls, .gql or .json file.`, true);
    return;
  }
  await addSchema('schema', { fileName: file.name, text: await file.text() }, `Checking and saving ${file.name}…`);
}

function showFailures(failures) {
  state.failures = failures;
  const list = $('failure-list');
  const hadFocus = list.contains(document.activeElement);
  list.replaceChildren(
    ...failures.map((failure) => {
      const label = `${failure.name ? `${failure.name}: ` : ''}${failure.effect} for ${failure.target}${
        failure.chance < 1 ? `, ${Math.round(failure.chance * 100)} % of requests` : ''
      }`;
      const box = el('input', {
        type: 'checkbox',
        checked: failure.enabled,
        on: {
          change: () => act(async () => {
            // Not shown again, so that the checkbox keeps the focus.
            state.failures = (await call('PUT', 'failure', { index: failure.index, failure, enabled: box.checked })).failures;
          }, `${label}: ${box.checked ? 'on' : 'off'}.`).then((ok) => { if (!ok) box.checked = !box.checked; }),
        },
      });
      const remove = el('button', {
        type: 'button',
        textContent: 'Remove',
        aria: { label: `Remove ${label}` },
        on: {
          click: () => act(async () => {
            showFailures((await call('DELETE', 'failure', { index: failure.index, failure })).failures);
          }, 'Failure removed.'),
        },
      });
      return el('li', {}, el('label', { className: 'check' }, box, label), remove);
    }),
  );
  if (failures.length === 0) list.append(el('li', {}, el('span', { textContent: 'No failures. Every request is answered normally.' })));
  if (hadFocus) {
    $('failures-title').tabIndex = -1;
    $('failures-title').focus();
  }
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
  const load = ++loads;
  const type = $('type').value;
  if (!type) {
    $('objects').replaceChildren(el('tr', {}, el('td', { colSpan: 4, textContent: 'No type in this schema has an ID.' })));
    return;
  }
  const query = new URLSearchParams({ type, offset, search: $('search').value });
  const { total, objects, deleted } = await call('GET', `objects?${query}`);
  // A newer search was started, and its answer can be here already.
  if (load !== loads) return;
  if (objects.length === 0 && offset > 0) {
    // The objects of the last page are gone.
    offset = Math.max(0, Math.ceil(total / pageSize) - 1) * pageSize;
    return loadObjects();
  }
  $('objects').replaceChildren(
    ...objects.map((object) => el('tr', {},
      el('td', { className: 'mono', textContent: object.id }),
      el('td', { textContent: object.label }),
      el('td', { className: 'whole', textContent: object.isNew ? 'New' : object.isChanged ? 'Changed' : 'Generated' }),
      el('td', {}, el('button', {
        type: 'button',
        textContent: 'Edit',
        aria: { label: `Edit ${object.id}` },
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
      el('button', {
        type: 'button',
        textContent: 'Bring back',
        aria: { label: `Bring back ${id}` },
        on: { click: () => change('POST', 'object/restore', { type, id }, `${id} is back.`) },
      }),
    )),
  );
}

// Sends a change to the data, then shows the new data.
function change(method, path, body, done) {
  return act(async () => {
    await call(method, path, body);
    await loadState();
  }, done);
}

function edit(object) {
  open = object;
  $('editor-title').textContent = object.id ? `${object.type} ${object.id}` : `New ${object.type}`;
  $('values').value = JSON.stringify(object.values, null, 2);
  $('editor-error').textContent = '';
  $('delete').hidden = !object.id;
  // An object that was created has no generated data to go back to.
  $('restore').hidden = object.isNew || !object.changed?.length;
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
    $('editor-error').textContent = `This is not valid JSON: ${error.message}. Fix it, then save again.`;
    return;
  }
  const { type, id, values: before } = open;
  if (id && values && typeof values === 'object' && !Array.isArray(values)) {
    // Only what was edited: the app can change other fields while this is open.
    values = Object.fromEntries(Object.entries(values)
      .filter(([name, value]) => JSON.stringify(value) !== JSON.stringify(before[name])));
  }
  try {
    const saved = id ? await call('PUT', 'object', { type, id, values }) : await call('POST', 'objects', { type, values });
    $('editor').close();
    await loadState();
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

$('copy').addEventListener('click', () => copy($('address'), $('copy')));
$('choose').addEventListener('click', () => $('file').click());
$('file').addEventListener('change', () => {
  addFile($('file').files[0]);
  $('file').value = '';
});
// A file dropped next to the drop zone would leave this page.
addEventListener('dragover', (event) => event.preventDefault());
addEventListener('drop', (event) => event.preventDefault());
$('drop').addEventListener('dragover', () => $('drop').classList.add('over'));
$('drop').addEventListener('dragleave', () => $('drop').classList.remove('over'));
$('drop').addEventListener('drop', (event) => {
  $('drop').classList.remove('over');
  addFile(event.dataTransfer.files[0]);
});
$('fetch-form').addEventListener('submit', (event) => {
  event.preventDefault();
  const address = $('fetch-address').value.trim();
  const authorization = $('fetch-authorization').value.trim();
  addSchema(
    'schema/fetch',
    authorization ? { address, authorization } : { address },
    `Asking ${address} for its schema…`,
  );
});
$('effect').addEventListener('change', showEffect);
$('failure-form').addEventListener('submit', (event) => {
  event.preventDefault();
  act(async () => {
    showFailures((await call('POST', 'failures', newFailure())).failures);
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

watch();
