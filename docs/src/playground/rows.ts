import type { ScalarOption } from './build-yaml.ts';
import { $, button, h } from './dom.ts';
import { checkHeader } from './request.ts';
import { maxFieldLength } from './share.ts';
import type { Header } from './types.ts';

function field(label: string, value: string, placeholder: string, onInput: (value: string) => void) {
  const input = h('input', { type: 'text', placeholder, autocomplete: 'off', autocapitalize: 'off', spellcheck: 'false' });
  input.value = value;
  input.addEventListener('input', () => onInput(input.value));
  return { input, element: h('label', { class: 'field' }, h('span', {}, label), input) };
}

/** Removes [row] and keeps the keyboard focus nearby. */
function removeRow(row: HTMLElement, addButton: HTMLElement): void {
  const next = (row.nextElementSibling ?? row.previousElementSibling)?.querySelector('input');
  row.remove();
  (next ?? addButton).focus();
}

const sensitive = /auth|cookie|token|key|secret|pass|session|credential|signature/i;

/** Shows [headers] as editable rows and changes the array in place. */
export function showHeaders(headers: Header[], onChange: () => void): void {
  $('headers').replaceChildren(...headers.map((header) => headerRow(headers, header, onChange)));
}

export function addHeader(headers: Header[], onChange: () => void): void {
  const header = { name: '', value: '', enabled: true };
  headers.push(header);
  const row = headerRow(headers, header, onChange);
  $('headers').append(row);
  row.querySelector('input')!.focus();
  onChange();
}

let rows = 0;

function headerRow(headers: Header[], header: Header, onChange: () => void): HTMLElement {
  let shown = false;
  const warning = h('p', { class: 'note warning', id: `header-note-${++rows}` });
  const name = field('Header name', header.name, 'Authorization', (value) => {
    header.name = value;
    update();
  });
  const value = field('Header value', header.value, '', (text) => {
    header.value = text;
    update();
  });
  for (const { input } of [name, value]) input.setAttribute('aria-describedby', warning.id);
  // Keeps password managers from offering to store a token.
  value.input.setAttribute('data-1p-ignore', '');
  value.input.setAttribute('data-lpignore', 'true');
  const toggle = button('Show', () => {
    shown = !shown;
    update();
  });
  const enabled = h('input', { type: 'checkbox' });
  enabled.checked = header.enabled;
  enabled.addEventListener('change', () => {
    header.enabled = enabled.checked;
    update();
  });
  const row = h(
    'li',
    { class: 'row header-row' },
    name.element,
    h('div', { class: 'secret' }, value.element, toggle),
    h(
      'div',
      { class: 'row-actions' },
      h('label', { class: 'check' }, enabled, h('span', {}, 'Send')),
      button('Remove', () => {
        headers.splice(headers.indexOf(header), 1);
        removeRow(row, $('add-header'));
        onChange();
      }),
    ),
    warning,
  );

  const show = () => {
    const secret = !header.name.trim() || sensitive.test(header.name);
    value.input.type = secret && !shown ? 'password' : 'text';
    toggle.hidden = !secret;
    toggle.textContent = shown ? 'Hide' : 'Show';
    toggle.setAttribute('aria-label', `${shown ? 'Hide' : 'Show'} value of ${header.name.trim() || 'this header'}`);
    const problem = checkHeader(header);
    warning.textContent = problem ?? '';
    warning.hidden = !problem;
  };
  const update = () => {
    show();
    onChange();
  };
  show();
  return row;
}

/** Shows [scalars] as editable rows and changes the array in place. */
export function showScalars(scalars: ScalarOption[], onChange: () => void): void {
  $('scalars').replaceChildren(...scalars.map((scalar) => scalarRow(scalars, scalar, onChange)));
}

export function addScalar(scalars: ScalarOption[], graphqlType: string, onChange: () => void): HTMLElement {
  const scalar = { graphqlType, dartType: graphqlType ? 'String' : '', imports: '', parserImport: '' };
  scalars.push(scalar);
  const row = scalarRow(scalars, scalar, onChange);
  $('scalars').append(row);
  onChange();
  return row;
}

function scalarRow(scalars: ScalarOption[], scalar: ScalarOption, onChange: () => void): HTMLElement {
  const part = (key: keyof ScalarOption, label: string, placeholder: string) => {
    const { input, element } = field(label, scalar[key], placeholder, (value) => {
      scalar[key] = value;
      onChange();
    });
    input.maxLength = maxFieldLength;
    return element;
  };
  const row = h(
    'li',
    { class: 'row scalar-row' },
    part('graphqlType', 'GraphQL scalar', 'DateTime'),
    part('dartType', 'Dart type', 'DateTime'),
    part('imports', 'Imports for the type', 'package:app/type.dart'),
    part('parserImport', 'Converter import', 'package:app/parsers.dart'),
    h(
      'div',
      { class: 'row-actions' },
      button('Remove', () => {
        scalars.splice(scalars.indexOf(scalar), 1);
        removeRow(row, $('add-scalar'));
        onChange();
      }),
    ),
  );
  return row;
}
