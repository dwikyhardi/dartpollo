/** The generator options the page offers, named after their build.yaml keys. */
export interface ScalarOption {
  graphqlType: string;
  dartType: string;
  /** Package imports the Dart type needs, separated by commas. */
  imports: string;
  parserImport: string;
}

export interface Options {
  fileName: string;
  generateHelpers: boolean;
  generateQueries: boolean;
  optimizeDocumentNodes: boolean;
  convertEnumToString: boolean;
  appendTypeName: boolean;
  typeNameField: string;
  namingScheme: 'pathedWithTypes' | 'pathedWithFields' | 'simple';
  /** Lint names, separated by commas. */
  ignoreForFile: string;
  scalars: ScalarOption[];
}

export const namingSchemes = ['pathedWithTypes', 'pathedWithFields', 'simple'] as const;

/** Defaults follow the generator's own, so an untouched page matches an empty `options`. */
export const defaultOptions: Options = {
  fileName: 'operations',
  generateHelpers: true,
  generateQueries: true,
  optimizeDocumentNodes: false,
  convertEnumToString: false,
  appendTypeName: false,
  typeNameField: '__typename',
  namingScheme: 'pathedWithTypes',
  ignoreForFile: '',
  scalars: [],
};

export const schemaPath = 'schema.graphql';
export const fragmentsPath = 'lib/graphql/fragments/shared.graphql';
export const operationsPath = (options: Options) =>
  `lib/graphql/${/^\w+$/.test(options.fileName) ? options.fileName : defaultOptions.fileName}.graphql`;

export const list = (text: string) => text.split(',').map((item) => item.trim()).filter(Boolean);

/** Quotes everything YAML could read as something other than this exact text. */
function scalar(text: string): string {
  const plain = /^[A-Za-z_][\w./:]*$/.test(text) && !text.endsWith(':');
  return plain && !/^(true|false|null|yes|no|on|off)$/i.test(text) ? text : JSON.stringify(text);
}

/** Writes the build.yaml that both the page's generator and a real project use. */
export function buildYaml(options: Options, hasFragments: boolean): string {
  const lines = [
    'targets:',
    '  $default:',
    '    sources:',
    '      - $package$',
    '      - pubspec.yaml',
    '      - lib/**',
    `      - ${schemaPath}`,
    '    builders:',
    '      dartpollo_generator|dartpollo:',
    '        options:',
    `          generate_helpers: ${options.generateHelpers}`,
    `          generate_queries: ${options.generateQueries}`,
    `          optimize_document_nodes: ${options.optimizeDocumentNodes}`,
  ];
  if (options.convertEnumToString) lines.push('          convert_enum_to_string: true');

  const ignored = list(options.ignoreForFile);
  if (ignored.length) {
    lines.push('          ignore_for_file:', ...ignored.map((name) => `            - ${scalar(name)}`));
  }

  const scalars = options.scalars.filter(({ graphqlType, dartType }) => graphqlType.trim() && dartType.trim());
  if (scalars.length) lines.push('          scalar_mapping:');
  for (const { graphqlType, dartType, imports, parserImport } of scalars) {
    lines.push(`            - graphql_type: ${scalar(graphqlType.trim())}`);
    const packages = list(imports);
    if (packages.length) {
      lines.push(
        '              dart_type:',
        `                name: ${scalar(dartType.trim())}`,
        '                imports:',
        ...packages.map((name) => `                  - ${scalar(name)}`),
      );
    } else {
      lines.push(`              dart_type: ${scalar(dartType.trim())}`);
    }
    if (parserImport.trim()) lines.push(`              custom_parser_import: ${scalar(parserImport.trim())}`);
  }

  lines.push(
    '          schema_mapping:',
    `            - schema: ${schemaPath}`,
    `              queries_glob: ${operationsPath(options)}`,
  );
  if (hasFragments) lines.push(`              fragments_glob: ${fragmentsPath}`);
  if (options.appendTypeName) lines.push('              append_type_name: true');
  const typeNameField = options.typeNameField.trim();
  if (typeNameField && typeNameField !== defaultOptions.typeNameField) {
    lines.push(`              type_name_field: ${scalar(typeNameField)}`);
  }
  if (options.namingScheme !== defaultOptions.namingScheme) {
    lines.push(`              naming_scheme: ${options.namingScheme}`);
  }
  return `${lines.join('\n')}\n`;
}

export interface Sources {
  schema: string;
  operations: string;
  fragments: string;
  options: Options;
}

/** Comments alone are not a fragments file; the builder would reject it. */
const hasText = (graphql: string) => graphql.replace(/#.*$/gm, '').trim() !== '';

/** What the worker needs: the build.yaml and the files it refers to. */
export function projectFiles({ schema, operations, fragments, options }: Sources) {
  const files: Record<string, string> = { [schemaPath]: schema, [operationsPath(options)]: operations };
  const withFragments = hasText(fragments);
  if (withFragments) files[fragmentsPath] = fragments;
  return { buildYaml: buildYaml(options, withFragments), files };
}
