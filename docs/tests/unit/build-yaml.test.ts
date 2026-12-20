import assert from 'node:assert/strict';
import { test } from 'node:test';
import { buildYaml, defaultOptions, fragmentsPath, operationsPath, projectFiles } from '../../src/playground/build-yaml.ts';

const scalars = (dartType: string) => [{ graphqlType: 'Date', dartType, imports: '', parserImport: '' }];

test('text YAML would misread is quoted', () => {
  const written = (dartType: string) => /dart_type: (.*)/.exec(buildYaml({ ...defaultOptions, scalars: scalars(dartType) }, false))?.[1];
  for (const plain of ['DateTime', 'package:a/b.dart', '_Private']) assert.equal(written(plain), plain);
  for (const odd of ['true', 'NULL', 'no', 'Map<String, dynamic>', '#tag', '5', '- x', 'a: b', 'ends:', '"quote"', "it's", '*anchor']) {
    assert.equal(written(odd), JSON.stringify(odd));
  }
  // A line break must stay inside its quotes and not start a new YAML key.
  assert.equal(written('a\nevil: true'), '"a\\nevil: true"');
});

test('a file name that is not a plain word falls back to the default', () => {
  for (const fileName of ['', '../x', 'a b', 'a.b', 'a\nb']) {
    assert.equal(operationsPath({ ...defaultOptions, fileName }), 'lib/graphql/operations.graphql');
  }
  assert.equal(operationsPath({ ...defaultOptions, fileName: 'viewer' }), 'lib/graphql/viewer.graphql');
});

test('fragments are part of the project only when there are any', () => {
  const sources = { schema: 's', operations: 'o', options: defaultOptions };
  const without = projectFiles({ ...sources, fragments: ' # only a comment\n' });
  assert.deepEqual(Object.keys(without.files), ['schema.graphql', 'lib/graphql/operations.graphql']);
  assert.ok(!without.buildYaml.includes('fragments_glob'));
  const withFragments = projectFiles({ ...sources, fragments: 'fragment F on T { a }' });
  assert.equal(withFragments.files[fragmentsPath], 'fragment F on T { a }');
  assert.match(withFragments.buildYaml, new RegExp(`fragments_glob: ${fragmentsPath}`));
});

test('half-filled scalar rows are left out', () => {
  assert.ok(!buildYaml({ ...defaultOptions, scalars: scalars(' ') }, false).includes('scalar_mapping'));
});
