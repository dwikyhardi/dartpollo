# dartpollo_generator

[Documentation](https://dwikyhardi.github.io/dartpollo/) · [Getting started](https://dwikyhardi.github.io/dartpollo/getting-started/)

This package generates Dart types for responses and inputs, and operation documents, from local GraphQL SDL and operations. The [dartpollo](https://pub.dev/packages/dartpollo) runtime is optional. The generated documents also work with `package:graphql`. The generator reads a local schema file and does not fetch one.

## Installation

These instructions are for the published version `0.2.0`, which needs Dart `^3.10.0`. The [quickstart](https://dwikyhardi.github.io/dartpollo/getting-started/) shows every file and the expected output.

```yaml
dependencies:
  equatable: ^2.0.8
  gql: ^1.0.1
  json_annotation: ^4.12.0

dev_dependencies:
  build_runner: ^2.10.0
  dartpollo_generator: 0.2.0
  json_serializable: ^6.11.0
```

## Setup

1. Add your GraphQL schema to your project root, for example as `schema.graphql`.

2. Create a `build.yaml` in your project root:

```yaml
targets:
  $default:
    sources:
      - $package$
      - pubspec.yaml
      - lib/**
      - schema.graphql
    builders:
      dartpollo_generator|dartpollo:
        options:
          generate_helpers: false
          generate_queries: true
          optimize_document_nodes: false
          schema_mapping:
            - schema: schema.graphql
              queries_glob: lib/graphql/viewer.graphql
```

3. Write your GraphQL queries as `.graphql` files under `lib/`.

4. Run the generator:

```bash
dart run build_runner build --delete-conflicting-outputs
```

This writes a `.graphql.dart` library and a `.graphql.g.dart` serializer for each mapping. All operation files that a mapping matches go into one library. Keep the fragment glob separate from operation files.

## Configuration

Set the options in `build.yaml`, under the `dartpollo_generator|dartpollo` builder key.

### Top-level options (`GeneratorOptions`)

| Option | Type | Default | Description |
|---|---|---|---|
| `generate_helpers` | `bool` | `true` | Whether to generate a `GraphQLQuery` class for each operation |
| `generate_queries` | `bool` | `true` | Whether to generate query documents and operation names |
| `scalar_mapping` | `List<ScalarMap>` | `[]` | Dart types for custom scalars. See [Scalar mapping](#scalar-mapping-scalarmap) |
| `fragments_glob` | `String?` | `null` | Glob pattern for shared fragment files applied to all queries |
| `schema_mapping` | `List<SchemaMap>` | `[]` | Which queries belong to which schema. See [Schema mapping](#schema-mapping-schemamap) |
| `ignore_for_file` | `List<String>` | `[]` | Linter rules to ignore in generated files. The generator adds them as `// ignore_for_file:` comments |
| `convert_enum_to_string` | `bool` | `false` | Convert GraphQL enums to plain `String` types instead of Dart enums |
| `optimize_document_nodes` | `bool` | `false` | Keep this false in 0.2.0. Optimized output drops selection directives and changes inline enum literals to null. With `generate_helpers: false`, it also lacks an import |

### Schema mapping (`SchemaMap`)

Each entry in `schema_mapping` configures how a GraphQL schema maps to query files:

| Option | Type | Default | Description |
|---|---|---|---|
| `schema` | `String?` | `null` | Path to the GraphQL schema file, or a glob for a schema in several files |
| `queries_glob` | `String?` | `null` | Glob pattern for `.graphql` query files |
| `fragments_glob` | `String?` | `null` | Glob pattern for fragment files specific to this schema |
| `type_name_field` | `String` | `__typename` | The field that holds the type name in this schema |
| `append_type_name` | `bool` | `false` | Whether to add the type name field to selections and generated classes |
| `convert_enum_to_string` | `bool` | `false` | Convert enums to strings for this schema mapping only |
| `naming_scheme` | `NamingScheme` | `pathedWithTypes` | The naming scheme for generated class names |

#### Naming schemes

| Value | Description |
|---|---|
| `pathedWithTypes` | The default. A nested class has the names of the previous types as its prefix. Some schemas give duplicate names. |
| `pathedWithFields` | A nested class has the names of the previous fields as its prefix. |
| `simple` | A class has only the GraphQL type name. This usually gives duplicate names unless you use aliases. |

### Scalar mapping (`ScalarMap`)

Each entry in `scalar_mapping` maps a GraphQL scalar type to a Dart type:

| Option | Type | Description |
|---|---|---|
| `graphql_type` | `String?` | The name of the GraphQL scalar, such as `DateTime` or `JSON` |
| `dart_type` | `DartType` | The Dart type to map to, as described below |
| `custom_parser_import` | `String?` | Import path of your custom parser, if you have one |

Write a `DartType` as a string with the type name, or as an object:

| Option | Type | Description |
|---|---|---|
| `name` | `String?` | The name of the Dart type, such as `DateTime` or `Map<String, dynamic>` |
| `imports` | `List<String>` | The imports that this type needs |

#### Scalar mapping example

```yaml
options:
  scalar_mapping:
    - graphql_type: timestamptz
      dart_type:
        name: DateTime
    - graphql_type: JSON
      dart_type:
        name: Map<String, dynamic>
    - graphql_type: BigDecimal
      dart_type:
        name: Decimal
        imports:
          - 'package:decimal/decimal.dart'
      custom_parser_import: 'package:my_app/parsers.dart'
```

### Full configuration example

```yaml
targets:
  $default:
    sources:
      - $package$
      - pubspec.yaml
      - lib/**
      - schema.graphql
    builders:
      dartpollo_generator|dartpollo:
        options:
          generate_helpers: false
          generate_queries: true
          optimize_document_nodes: false
          convert_enum_to_string: false
          ignore_for_file:
            - must_be_immutable
          fragments_glob: lib/fragments/**.graphql
          scalar_mapping:
            - graphql_type: timestamptz
              dart_type:
                name: DateTime
            - graphql_type: JSON
              dart_type:
                name: Map<String, dynamic>
          schema_mapping:
            - schema: schema.graphql
              queries_glob: lib/graphql/viewer.graphql
              naming_scheme: pathedWithTypes
              type_name_field: __typename
              append_type_name: false
```

The [developer guide example](https://github.com/dwikyhardi/dartpollo/tree/main/docs/examples/developer-guide) has another complete `build.yaml`.

## Related packages

- [dartpollo](https://pub.dev/packages/dartpollo) is the GraphQL client that runs the generated queries.
- [dartpollo_annotation](https://pub.dev/packages/dartpollo_annotation) contains the types that the client and the generator share.
