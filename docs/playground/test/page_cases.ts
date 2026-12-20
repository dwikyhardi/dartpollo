// Prints the page's own examples, and every option changed one at a time, as
// `[{name, buildYaml, files}]`. Run with Node; used by the Dart tests.
import { readFileSync } from 'node:fs';
import { defaultOptions, namingSchemes, projectFiles, type Options } from '../../src/playground/build-yaml.ts';

const root = new URL('../../../', import.meta.url);
const read = (path?: string) => (path ? readFileSync(new URL(path, root), 'utf8') : '');
const examples = JSON.parse(read('docs/src/playground/examples.json'));

const sources = (id: string, change: Partial<Options> = {}) => {
  const example = examples.find((entry: { id: string }) => entry.id === id);
  return {
    schema: read(example.schema),
    operations: read(example.operations),
    fragments: read(example.fragments),
    options: { ...defaultOptions, ...example.options, ...change },
  };
};

const scalar = { graphqlType: 'AccountId', dartType: 'String', imports: '', parserImport: '' };
const changes: [string, Partial<Options>][] = [
  ['generate_helpers', { generateHelpers: true }],
  ['generate_helpers off', { generateHelpers: false }],
  ['generate_queries off', { generateHelpers: false, generateQueries: false }],
  ['optimize_document_nodes', { generateHelpers: true, optimizeDocumentNodes: true }],
  ['convert_enum_to_string', { convertEnumToString: true }],
  ['append_type_name', { appendTypeName: true }],
  ['type_name_field', { appendTypeName: true, typeNameField: 'id' }],
  ...namingSchemes.map((namingScheme): [string, Partial<Options>] => [`naming_scheme ${namingScheme}`, { namingScheme }]),
  ['ignore_for_file', { ignoreForFile: 'unused_import, must_be_immutable' }],
  ['scalar_mapping as text', { scalars: [scalar] }],
  ['scalar_mapping with a type that needs quotes', { scalars: [{ ...scalar, dartType: 'Map<String, dynamic>' }] }],
  ['scalar_mapping with imports', { scalars: [{ ...scalar, dartType: 'Id', imports: 'package:a/a.dart, package:b/b.dart' }] }],
  ['scalar_mapping with a parser', { scalars: [{ ...scalar, dartType: 'Id', parserImport: 'package:a/parse.dart' }] }],
];

const cases = [
  ...examples.map(({ id }: { id: string }) => ({ name: `example ${id}`, ...projectFiles(sources(id)) })),
  ...examples.flatMap(({ id }: { id: string }) =>
    changes.map(([name, change]) => ({ name: `${id}: ${name}`, ...projectFiles(sources(id, change)) }))),
];
process.stdout.write(JSON.stringify(cases));
