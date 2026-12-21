import { readShared } from './share.ts';
import type { Header, Work } from './types.ts';

const prefix = 'dartpollo-playground:';
const workKey = `${prefix}work`;
const headersKey = `${prefix}headers`;

/** Storage can be blocked, full, or changed by another site on this origin. */
function attempt<T>(action: () => T, fallback: T): T {
  try {
    return action();
  } catch {
    return fallback;
  }
}

const read = (key: string): unknown => JSON.parse(localStorage.getItem(key) ?? 'null');

function write(key: string, value: unknown): boolean {
  return attempt(() => {
    localStorage.setItem(key, JSON.stringify(value));
    return true;
  }, false);
}

export function loadWork(): Work | null {
  return attempt(() => {
    const saved = read(workKey);
    if (saved === null) return null;
    const { variables = '', endpoint = '', ...rest } = readShared(saved);
    const { linkHost } = saved as { linkHost?: unknown };
    return { ...rest, variables, endpoint, ...(typeof linkHost === 'string' ? { linkHost } : {}) };
  }, null);
}

/** False when the browser did not keep the work. Never stores headers. */
export function saveWork(work: Work): boolean {
  return write(workKey, { ...readShared(work), linkHost: work.linkHost });
}

export function loadHeaders(): Header[] | null {
  return attempt(() => {
    const saved = read(headersKey);
    if (!Array.isArray(saved)) return null;
    return saved.map(({ name, value, enabled }) => {
      if (typeof name !== 'string' || typeof value !== 'string' || typeof enabled !== 'boolean') throw new TypeError();
      return { name, value, enabled };
    });
  }, null);
}

/** Call only while "Remember on this device" is ticked. */
export function saveHeaders(headers: Header[]): boolean {
  return write(headersKey, headers.map(({ name, value, enabled }) => ({ name, value, enabled })));
}

export function forgetHeaders(): void {
  attempt(() => localStorage.removeItem(headersKey), undefined);
}

export function clearAll(): void {
  attempt(() => {
    const keys = Array.from({ length: localStorage.length }, (_, index) => localStorage.key(index));
    for (const key of keys) if (key?.startsWith(prefix)) localStorage.removeItem(key);
  }, undefined);
}
