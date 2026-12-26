/** The element with this id, which the page always contains. */
export const $ = <T extends HTMLElement = HTMLElement>(id: string) => document.getElementById(id) as T;

/** Creates an element; text children are always plain text. */
export function h<K extends keyof HTMLElementTagNameMap>(
  tag: K,
  attributes: Record<string, string> = {},
  ...children: (Node | string)[]
): HTMLElementTagNameMap[K] {
  const element = document.createElement(tag);
  for (const [name, value] of Object.entries(attributes)) element.setAttribute(name, value);
  element.append(...children);
  return element;
}

export function button(label: string, onClick: () => void, attributes: Record<string, string> = {}): HTMLButtonElement {
  const element = h('button', { type: 'button', ...attributes }, label);
  element.addEventListener('click', onClick);
  return element;
}

let announcement: ReturnType<typeof setTimeout> | undefined;

/** Reads [text] out through the page's one live region. */
export function announce(text: string): void {
  // Emptying first makes screen readers repeat an identical message.
  $('announcer').textContent = '';
  clearTimeout(announcement);
  announcement = setTimeout(() => ($('announcer').textContent = text), 100);
}

/** Wires an ARIA tab list: arrows, Home and End move and select. */
export function wireTabs(list: HTMLElement): (id: string) => void {
  const tabs = Array.from(list.querySelectorAll<HTMLElement>('[role=tab]'));
  const select = (id: string) => {
    for (const tab of tabs) {
      const selected = tab.id === id;
      tab.setAttribute('aria-selected', String(selected));
      tab.tabIndex = selected ? 0 : -1;
      $(tab.getAttribute('aria-controls')!).hidden = !selected;
    }
  };
  for (const [index, tab] of tabs.entries()) {
    tab.addEventListener('click', () => select(tab.id));
    tab.addEventListener('keydown', (event) => {
      const next = { ArrowRight: index + 1, ArrowLeft: index - 1 + tabs.length, Home: 0, End: tabs.length - 1 }[event.key];
      if (next === undefined) return;
      event.preventDefault();
      const target = tabs[next % tabs.length];
      select(target.id);
      target.focus();
    });
  }
  return select;
}

let lastAnswer: Promise<string> = Promise.resolve('');

/**
 * Asks in a modal dialog. Resolves with the chosen button's value, or '' for
 * Cancel and Escape. A second question waits, so it cannot get the first one's answer.
 */
export const ask = (title: string, lines: string[], choices: { label: string; value: string }[]): Promise<string> =>
  (lastAnswer = lastAnswer.then(() => showQuestion(title, lines, choices)));

function showQuestion(title: string, lines: string[], choices: { label: string; value: string }[]): Promise<string> {
  const dialog = $<HTMLDialogElement>('ask');
  $('ask-title').textContent = title;
  $('ask-text').replaceChildren(...lines.map((line) => h('p', {}, line)));
  $('ask-choices').replaceChildren(
    ...choices.map(({ label, value }) => button(label, () => dialog.close(value))),
    // Gets the focus first, so a second press of Enter confirms nothing.
    button('Cancel', () => dialog.close(''), { autofocus: '' }),
  );
  // Escape closes without a value, so an earlier answer must not remain.
  dialog.returnValue = '';
  dialog.showModal();
  return new Promise((resolve) => dialog.addEventListener('close', () => resolve(dialog.returnValue), { once: true }));
}

/** Stays on the page until it is taken back. */
let warning = '';
let copied: ReturnType<typeof setTimeout> | undefined;

/** Shows a lasting problem, and reads it out once rather than on every change. */
export function warn(text: string): void {
  clearTimeout(copied);
  $('toast').textContent = text;
  if (warning !== text) announce(text);
  warning = text;
}

/** Takes the warning [text] back, if it is the one that lasts. */
export function unwarn(text: string): void {
  if (warning !== text) return;
  warning = '';
  if ($('toast').textContent === text) $('toast').textContent = '';
}

export async function copy(text: string, what: string): Promise<void> {
  try {
    await navigator.clipboard.writeText(text);
    announce(`${what} copied.`);
    $('toast').textContent = `${what} copied.`;
  } catch {
    announce('The browser did not allow copying.');
    $('toast').textContent = 'The browser did not allow copying. Select the text and copy it.';
  }
  clearTimeout(copied);
  copied = setTimeout(() => ($('toast').textContent = warning), 4000);
}
