import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';
import { defaultOptions } from '../../src/playground/build-yaml.ts';
import { clearAll, forgetHeaders, loadHeaders, loadWork, saveHeaders, saveWork } from '../../src/playground/storage.ts';
import type { Work } from '../../src/playground/types.ts';

const work: Work = {
  schema: 'type Query { a: Int }',
  operations: '{ a }',
  fragments: '',
  options: defaultOptions,
  variables: '{}',
  endpoint: 'https://example.com/',
  linkHost: 'example.com',
};
const headers = [{ name: 'Authorization', value: 'top-secret-value', enabled: true }];

const saved = new Map<string, string>();
const storage = {
  getItem: (key: string) => saved.get(key) ?? null,
  setItem: (key: string, value: string) => void saved.set(key, value),
  removeItem: (key: string) => void saved.delete(key),
  key: (index: number) => [...saved.keys()][index] ?? null,
  get length() {
    return saved.size;
  },
};
const use = (descriptor: PropertyDescriptor) => Object.defineProperty(globalThis, 'localStorage', { configurable: true, ...descriptor });

beforeEach(() => {
  saved.clear();
  use({ value: storage });
});

test('work and headers come back as saved, under separate keys', () => {
  assert.equal(loadWork(), null);
  assert.equal(loadHeaders(), null);
  assert.equal(saveWork(work), true);
  assert.equal(saveHeaders(headers), true);
  assert.deepEqual(loadWork(), work);
  assert.deepEqual(loadHeaders(), headers);
  forgetHeaders();
  assert.equal(loadHeaders(), null);
  assert.deepEqual(loadWork(), work);
});

test('saving work never stores headers', () => {
  saveWork({ ...work, headers } as Work);
  assert.ok(![...saved.values()].join().includes('top-secret-value'));
});

test('reset removes every key of the playground and nothing else', () => {
  saved.set('another-project', 'keep');
  saved.set('dartpollo-playground:older', 'x');
  saveWork(work);
  saveHeaders(headers);
  clearAll();
  assert.deepEqual([...saved], [['another-project', 'keep']]);
});

test('content another site on this origin changed is ignored, not trusted', () => {
  saveWork(work);
  saveHeaders(headers);
  const [workKey, headersKey] = saved.keys();
  for (const value of ['{', 'null', '5', '[]', '{"schema":5}', '{"options":{"scalars":[1]}}']) {
    saved.set(workKey, value);
    assert.equal(loadWork(), null, value);
  }
  for (const value of ['{', 'null', '{}', '[null]', '[{"name":1,"value":"","enabled":true}]', '[{"name":"a","value":"b"}]']) {
    saved.set(headersKey, value);
    assert.equal(loadHeaders(), null, value);
  }
});

test('blocked or full storage is reported and never throws', () => {
  use({
    get() {
      throw new DOMException('blocked', 'SecurityError');
    },
  });
  assert.equal(loadWork(), null);
  assert.equal(loadHeaders(), null);
  assert.equal(saveWork(work), false);
  assert.equal(saveHeaders(headers), false);
  forgetHeaders();
  clearAll();
  use({
    value: {
      ...storage,
      setItem() {
        throw new DOMException('full', 'QuotaExceededError');
      },
    },
  });
  assert.equal(saveWork(work), false);
});
