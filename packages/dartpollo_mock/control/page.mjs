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
