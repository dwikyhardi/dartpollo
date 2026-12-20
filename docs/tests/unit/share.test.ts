import assert from 'node:assert/strict';
import { test } from 'node:test';
import { deflateRawSync, inflateRawSync } from 'node:zlib';
import { buildYaml, defaultOptions, type Options } from '../../src/playground/build-yaml.ts';
import { decodeShare, encodeShare, keepShaped, maxLinkLength } from '../../src/playground/share.ts';
import type { Shared } from '../../src/playground/types.ts';

const shared: Shared = {
  schema: 'type Query { é: String } # 日本語 🎉',
  operations: '{ é }',
  fragments: '',
  options: {
    ...defaultOptions,
    namingScheme: 'simple',
    scalars: [{ graphqlType: 'Date', dartType: 'DateTime', imports: '', parserImport: '' }],
  },
};
const link = (content: unknown) => `#v1=${deflateRawSync(typeof content === 'string' ? content : JSON.stringify(content)).toString('base64url')}`;

test('content survives a link, with variables and address only when given', async () => {
  const hash = await encodeShare(shared);
  assert.match(hash, /^v1=[\w-]+$/);
  assert.deepEqual(await decodeShare(`#${hash}`), shared);
  const more = { ...shared, variables: '{"a":1}', endpoint: 'https://example.com/' };
  assert.deepEqual(await decodeShare(await encodeShare(more)), more);
});

test('headers and other extra fields never enter a link', async () => {
  const secret = { name: 'X-Secret-Name', value: 'top-secret-value', enabled: true };
  const everything = {
    ...shared,
    headers: [secret],
    linkHost: 'https://elsewhere.example',
    options: { ...shared.options, headers: [secret], scalars: [{ ...shared.options.scalars[0], headers: secret }] },
  };
  const hash = await encodeShare(everything);
  const raw = inflateRawSync(Buffer.from(hash.slice(3), 'base64url')).toString();
  for (const word of ['X-Secret-Name', 'top-secret-value', 'headers', 'elsewhere']) assert.ok(!raw.includes(word), word);
  assert.deepEqual(await decodeShare(hash), shared);
});

test('extra fields in a link are dropped, and missing ones get defaults', async () => {
  const opened = await decodeShare(link({ schema: 's', headers: [{ name: 'a' }], linkHost: 'x', options: { fileName: 'f', evil: 1 } }));
  assert.deepEqual(opened, { schema: 's', operations: '', fragments: '', options: { ...defaultOptions, fileName: 'f' } });
});

test('a link cannot hold so many or so long fields that the page freezes', async () => {
  const scalars = Array.from({ length: 60_000 }, () => ({ graphqlType: 'x'.repeat(50) }));
  const opened = await decodeShare(link({ options: { scalars, typeNameField: 'x'.repeat(100_000) } }));
  assert.equal(opened?.options.scalars.length, 500);
  assert.equal(opened?.options.typeNameField.length, 2000);
});

test('an address without a share link is not an error', async () => {
  for (const hash of ['', '#', '#schema', '#content']) assert.equal(await decodeShare(hash), null);
});

test('damaged links and wrong types are refused with a readable message', async () => {
  const whole = `#${await encodeShare(shared)}`;
  const broken = [
    '#v1=',
    '#v1=%%%',
    whole.slice(0, -8),
    link('not json'),
    link('null'),
    link([]),
    link({ schema: 1 }),
    link({ variables: {} }),
    link({ endpoint: ['https://example.com'] }),
    link({ options: 'x' }),
    link({ options: null }),
    link({ options: { generateHelpers: 'true' } }),
    link({ options: { namingScheme: 'other' } }),
    link({ options: { scalars: {} } }),
    link({ options: { scalars: [null] } }),
    link({ options: { scalars: [{ dartType: 5 }] } }),
  ];
  for (const hash of broken) await assert.rejects(decodeShare(hash), /damaged or incomplete/, hash.slice(0, 80));
  await assert.rejects(decodeShare('#v2=abc'), /another version/);
});

test('a small link cannot unpack into a huge one', async () => {
  const bomb = link({ schema: 'a'.repeat(50_000_000) });
  assert.ok(bomb.length < 100_000);
  await assert.rejects(decodeShare(bomb), /too much content/);
});

test('a schema that does not compress exceeds the length limit', async () => {
  const noise = Array.from({ length: 4000 }, (_, i) => Math.sin(i + 1)).join(' ');
  assert.ok((await encodeShare({ ...shared, schema: noise })).length > maxLinkLength);
  assert.ok((await encodeShare(shared)).length < maxLinkLength);
});

test('option values that could become code are reset, with the reason', () => {
  const pwned = 'void pwned() {}';
  const hostile: Options = {
    ...defaultOptions,
    fileName: `a';\n${pwned}`,
    typeNameField: `__typename }\n${pwned}`,
    ignoreForFile: `must_be_immutable\n${pwned}`,
    scalars: [{
      graphqlType: `Date\n${pwned}`,
      dartType: `DateTime x; ${pwned} DateTime`,
      imports: `package:a/a.dart';\n${pwned}//`,
      parserImport: `package:a/b.dart';\n${pwned}//`,
    }],
  };
  const { options, refused } = keepShaped(hostile);
  assert.deepEqual(options, { ...defaultOptions, scalars: [{ graphqlType: '', dartType: '', imports: '', parserImport: '' }] });
  assert.equal(refused.length, 7);
  assert.ok(refused.includes('ignore_for_file was reset, because "must_be_immutable\\nvoid pwned() {}" is not a list of lint names.'), refused.join('\n'));
  assert.ok(!buildYaml(options, false).includes('pwned'));
});

test('option values of the right shape are kept', () => {
  const fine: Options = {
    ...defaultOptions,
    fileName: 'my_operations',
    typeNameField: ' kind ',
    ignoreForFile: 'type=lint, must_be_immutable , UNUSED_IMPORT',
    scalars: [
      { graphqlType: 'Date', dartType: 'Map<String, List<int>>?', imports: 'package:my_app/scalars.dart, dart:core', parserImport: '../src/parse.dart' },
      { graphqlType: '', dartType: '', imports: '', parserImport: '' },
    ],
  };
  assert.deepEqual(keepShaped(fine), { options: fine, refused: [] });
});
