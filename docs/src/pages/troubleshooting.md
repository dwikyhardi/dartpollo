---
layout: ../layouts/DocsLayout.astro
title: Troubleshooting
description: Fix common generation, dependency, serialization and cache errors.
---

<header class="page-lead">

# Troubleshooting

Find the error or symptom below and follow its fix.

</header>

## Package version cannot be resolved

Use `0.2.0` as shown in [Getting started](../getting-started/). A version listed in the repository may not yet be published on pub.dev. For unreleased code, use the [local package setup](../configuration/#test-an-unreleased-checkout).

If `graphql` and `dartpollo` conflict on `gql_dedupe_link`, remove the one that you do not use. `graphql` 5.2.x and Dartpollo `0.2.0` need incompatible versions of `gql_dedupe_link`. Do not combine them with a dependency override.

## Generated-code analyzer warnings

In `0.2.0`, the generated models are mutable and use `Equatable`, which can cause the warning `must_be_immutable`. A custom scalar mapping also adds the import of its converters to libraries that do not use them, which causes `unused_import`. Add these codes to the generator's `ignore_for_file` option, as in the [example project](../examples/#offline-developer-recipes). The option affects only generated files, so the analyzer still checks your own code.

## GraphQL defaults do not apply

An omitted nullable input field, or an omitted variable without a GraphQL default, becomes an explicit null with the default serializer settings. A GraphQL default applies only when the key is absent. Variables with a default are left out when unset. Read [omission, null and defaults](../operations-and-variables/#omission-null-and-defaults), then check the variables map that you send, including nested inputs.

## Missing required configuration

**Message:** ``Missing `schema_mapping` configuration option. check `build.yaml` configuration``

Add at least one mapping under the builder's `options`.

**Message:** ``Missing `schema_map => schema` configuration option. check `build.yaml` configuration``

**Message:** ``Missing `schema_mapping => queries_glob required` configuration option. check `build.yaml` configuration``

Every mapping needs a local schema and an operation path or glob.

<span class="filename">build.yaml</span>

```yaml
schema_mapping:
  - schema: schema.graphql
    queries_glob: lib/graphql/viewer.graphql
```

## No files match a glob

**Message:** `Missing files for <pattern>`

Check that the path is relative to the package, that at least one file matches, and that the `sources` of the build target include it. To find the cause, replace the wildcard with one exact file.

## Schema matched as an operation

**Message:** ``One of your `queries_glob` configuration contains the path to the `schema` file!``

Move the schema out of the operation path, or make `queries_glob` more specific. The generator cannot read a schema as an operation.

## Unknown scalar

**Message:** ``Your `schema` file contains "X" scalar, but this scalar is not configured on `build.yaml`!``

Add `X` to `scalar_mapping`. The built-in scalars are `Boolean`, `Float`, `ID`, `UUID`, `JSONString`, `Int`, `GenericScalar`, and `String`.

## Missing operation root

**Message:** `Can't find the "Query" root type.`

The same exception may name `Mutation` or `Subscription`. Define the root type in the SDL, or declare its custom name:

<span class="filename">schema.graphql</span>

```graphql
schema {
  query: RootQuery
  mutation: RootMutation
}
```

## Missing fragment

**Message:** `Can't find the "FragmentName" in "ClassName".`

Put the fragment in the operation file, or in a file that the `fragments_glob` of the mapping or the top-level `fragments_glob` matches. The `sources` of the target must include that file.

## Duplicate generated classes

**Message:** ``Two classes were generated with the same name `Name` but with different selection set.``

Use `pathedWithTypes` or `pathedWithFields`, add GraphQL aliases, or put the operations in files with separate mappings. Duplicate names are most likely with the `simple` naming scheme.

## GraphQL file has no operation

**Message:** `GraphQL file contains no operations (query, mutation, or subscription).`

None of the files matched by `queries_glob` has an operation. Add one, or remove the mapping. Move fragment-only files to `fragments_glob`.

## Missing serializer part

**Symptom:** The generated `.graphql.dart` references a `.graphql.g.dart` file that does not exist.

Run all builders, not only the Dartpollo builder:

<span class="filename">Terminal</span>

```bash
dart pub get
dart run build_runner build
```

## Stale output

**Symptom:** Generated types no longer match the schema or operation after a change.

Do not edit generated files. Clean the build, then build again:

<span class="filename">Terminal</span>

```bash
dart run build_runner clean
dart pub get
dart run build_runner build
```

If the old output is still there, reduce the mapping to one exact schema and operation.

## Unexpected Dartpollo import

**Symptom:** Generator-only output imports `package:dartpollo/dartpollo.dart`.

`generate_helpers` defaults to true. Set it to false and build again:

<span class="filename">build.yaml</span>

```yaml
options:
  generate_helpers: false
  generate_queries: true
  optimize_document_nodes: false
```

## Optimized generator-only import failure

**Symptom:** Output references `DocumentNodeHelpers` without the import that defines it.

In `0.2.0`, this happens with `optimize_document_nodes: true` and `generate_helpers: false`. Keep `optimize_document_nodes` false. When it is true, it can also turn inline enum literals into null and drop selection directives, even with helpers enabled. See [document limitations](../reference/generated-api/#documents-and-names).

## `cacheOnly` execution miss

**Symptom:** `execute` throws `StateError` with `CachePolicy.cacheOnly`.

A cache miss is an empty stream, and `execute` waits for its first event. Use `stream` when an empty result is valid, or choose a policy that can reach the network.

## Cached data crosses users or endpoints

**Symptom:** A response that was stored for one user or endpoint appears for another.

The cache key contains the operation name, the printed document and the JSON variables. It does not contain the endpoint, the headers, the signed-in user or other request context. Never share a store namespace between users or endpoints. When the user changes, clear the store or use a separate one. See [cache isolation](../caching/#cache-isolation).

## Outdated configuration keys

Remove `use_graphql_data_class`, because the generator ignores it. Also remove `output` from the `schema_mapping` entries. It has no effect, because the output path comes from `queries_glob`. The build prints one warning with the entries that still have it. See [generated paths](../multiple-schemas/#generated-paths).

The [generator option reference](../reference/generator-options/) lists the current options.
