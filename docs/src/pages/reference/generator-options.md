---
layout: ../../layouts/DocsLayout.astro
title: Generator options
description: Generator settings, defaults and schema mapping options.
---

<header class="page-lead">

# Generator options

Configure these settings under `dartpollo_generator|dartpollo` in `build.yaml`.

</header>

## Top-level options

These options apply to the whole builder or to all schema mappings.

| Option | Type | Default | Scope | Effect |
|---|---|---:|---|---|
| `generate_helpers` | `bool` | `true` | Builder | Generates `GraphQLQuery` wrappers and the import of `dartpollo`. The wrappers need the documents, so the constants are generated even when `generate_queries` is false. |
| `generate_queries` | `bool` | `true` | Builder | Generates argument classes, operation-name constants and `DocumentNode` constants. |
| `scalar_mapping` | list | `[]` | Builder | Maps custom GraphQL scalar names to Dart types. Every scalar that an operation uses must be built in or mapped. |
| `fragments_glob` | `String?` | `null` | All mappings | Makes the matching fragments available to every mapping. The `sources` of the target must include the files. |
| `schema_mapping` | list | `[]` | Builder | Connects schemas with operations. At least one mapping is required. |
| `ignore_for_file` | list of `String` | `[]` | Generated files | Turns off these lint rules in the generated files. |
| `convert_enum_to_string` | `bool` | `false` | All mappings | Generates strings instead of enums. |
| `optimize_document_nodes` | `bool` | `false` | Documents | Keep false in `0.2.0` because of [document generation bugs](../generated-api/#documents-and-names). |

<span class="filename">build.yaml</span>

```yaml
options:
  generate_helpers: false
  generate_queries: true
  optimize_document_nodes: false
  schema_mapping:
    - schema: schema.graphql
      queries_glob: lib/graphql/viewer.graphql
```

## Schema mapping options

Each mapping connects one schema with a set of operations.

| Option | Type | Default | Required | Effect |
|---|---|---:|---:|---|
| `schema` | `String` | none | yes | Local SDL file or glob. The files that a glob matches form one schema. The build does not fetch a schema from a server. |
| `queries_glob` | `String` | none | yes | Operation file or glob. It must not include the schema or generated output. |
| `fragments_glob` | `String?` | `null` | no | Adds fragments only for this mapping. |
| `type_name_field` | `String` | `__typename` | no | The field with the type name, which the generated code uses to choose the class for an interface or a union. |
| `append_type_name` | `bool` | `false` | no | Adds the type name field to the selections. It does not rename types. |
| `convert_enum_to_string` | `bool` | `false` | no | Generates strings instead of enums for this mapping. The top-level option does this for all mappings. |
| `naming_scheme` | enum | `pathedWithTypes` | no | Sets how nested classes are named. `simple` can give two classes the same name. |

## Naming scheme values

| Value | A class name contains | Use this when |
|---|---|---|
| `pathedWithTypes` | The names of the parent types | You have no reason to change the default. Duplicate names are less likely. |
| `pathedWithFields` | The names of the parent fields | The field names tell your classes apart better than the type names. |
| `simple` | Only the name of its own type | Your schema and selections cannot produce duplicate class names. |

## Scalar mapping fields

Each entry maps a `graphql_type` to a `dart_type`. Write `dart_type` as a string, or as an object with the `name` of the type and the `imports` that it needs. `custom_parser_import` is the import of your own conversion functions, which the generated `JsonKey` annotations use.

<span class="filename">build.yaml</span>

```yaml
scalar_mapping:
  - graphql_type: DateTime
    dart_type: DateTime
  - graphql_type: Decimal
    dart_type:
      name: Decimal
      imports:
        - package:decimal/decimal.dart
    custom_parser_import: package:your_app/graphql/parsers.dart
```

The names of these functions contain the source type, the destination type, the list levels and the nullability. [GraphQL features](../../graphql-features/#custom-scalars-and-parsers) has an example.

## Output and source rules

The output path comes from `queries_glob`. `lib/graphql/viewer.graphql` produces `lib/__generated__/viewer.graphql.dart` and its `.g.dart`. Use exact operation paths, because a wildcard becomes part of the output file name.

The `sources` of the target must include all schema, operation and fragment files. [Configuration](../../configuration/) shows complete examples, and [troubleshooting](../../troubleshooting/) explains the error messages.
