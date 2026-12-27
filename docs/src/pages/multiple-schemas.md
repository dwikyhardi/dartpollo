---
layout: ../layouts/DocsLayout.astro
title: Multiple schemas
description: Set the schema, operations, fragments, naming and enum handling of each mapping.
---

<header class="page-lead">

# Multiple schemas

Use separate mappings for different APIs or groups of operations.

</header>

## Create one mapping per operation set

<span class="filename">build.yaml</span>

```yaml
options:
  generate_helpers: false
  generate_queries: true
  schema_mapping:
    - schema: schemas/github.graphql
      queries_glob: lib/graphql/github/viewer.graphql
      fragments_glob: lib/graphql/github/fragments/*.graphql
      naming_scheme: pathedWithTypes
      type_name_field: __typename
    - schema: schemas/catalog.graphql
      queries_glob: lib/graphql/catalog/products.graphql
      fragments_glob: lib/graphql/catalog/fragments/*.graphql
      convert_enum_to_string: true
      append_type_name: true
```

Each mapping can set its own fragments, naming scheme, enum handling and type name field.

## Generated paths

Dartpollo chooses the output paths. This operation path:

<span class="filename">Mapped operation</span>

```text
lib/graphql/viewer.graphql
```

produces:

<span class="filename">Generated files</span>

```text
lib/__generated__/viewer.graphql.dart
lib/__generated__/viewer.graphql.g.dart
```

## Organize several operations

Each mapping combines its matched operations into one library. Use exact file paths to get separate libraries. In `0.2.0`, `lib/graphql/*.graphql` writes a file with the literal name `*.graphql.dart`.

For example, two operations can share a fragment and generate separate libraries:

```text
schema.graphql
lib/
├── graphql/
│   ├── viewer.graphql
│   ├── update_viewer.graphql
│   └── fragments/user_identity.graphql
└── __generated__/
    ├── viewer.graphql.dart
    ├── viewer.graphql.g.dart
    ├── update_viewer.graphql.dart
    └── update_viewer.graphql.g.dart
```

Add these two entries to your builder options:

```yaml
schema_mapping:
  - schema: schema.graphql
    queries_glob: lib/graphql/viewer.graphql
  - schema: schema.graphql
    queries_glob: lib/graphql/update_viewer.graphql
    fragments_glob: lib/graphql/fragments/*.graphql
```

The mutation spreads `UserIdentity` for its `id` and `login` selections. The fragment file contains no operation, so it belongs only in `fragments_glob`. The `lib/**` entry in the quickstart's `sources` includes the operations and the fragments.

Application files under `lib/` can import each generated library directly:

```dart
import '__generated__/viewer.graphql.dart';
import '__generated__/update_viewer.graphql.dart';
```

Use Dart import prefixes when two libraries have a type with the same name. If two mappings produce the same output path, give their operation files different names.

## Prevent duplicate names

The default naming scheme, `pathedWithTypes`, puts the names of the parent types in each class name. This makes duplicate names less likely.

The `simple` scheme leaves the parent types out, so duplicate names are more likely. If two different classes get the same name, use `pathedWithTypes`, add GraphQL aliases, or put the operations in files with separate mappings.

## Shared options

The top-level `fragments_glob` and the top-level `convert_enum_to_string: true` apply to every mapping. Put settings for one schema in its own mapping.

Share a scalar mapping only when the APIs use the same JSON format for that scalar. If their formats differ, generate code in separate packages.

The [option reference](../reference/generator-options/) lists the settings of a mapping.
