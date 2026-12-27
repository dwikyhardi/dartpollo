---
layout: ../layouts/DocsLayout.astro
title: Integration modes
description: Choose what to generate for your GraphQL client.
---

<header class="page-lead">

# Integration modes

What Dartpollo should generate depends on the client you use.

</header>

## Generation settings

`generate_helpers` and `generate_queries` both default to `true`.

<table class="option-matrix">
  <thead><tr><th>Helpers</th><th>Queries</th><th>Generated result</th><th>Use this when</th></tr></thead>
  <tbody>
    <tr><td>false</td><td>false</td><td>Response, input, enum, and fragment types</td><td>Another tool supplies the request document</td></tr>
    <tr><td>false</td><td>true</td><td>Types, arguments, operation name, and <code>DocumentNode</code></td><td>You use <code>package:graphql</code> or another client that accepts a <code>DocumentNode</code></td></tr>
    <tr><td>true</td><td>false</td><td>Documents and Dartpollo wrappers, although queries are off</td><td>Avoid this combination</td></tr>
    <tr><td>true</td><td>true</td><td>Types, arguments, operation name, <code>DocumentNode</code>, and <code>GraphQLQuery</code> wrappers</td><td>You use an optional Dartpollo client</td></tr>
  </tbody>
</table>

The helpers need the operation documents. With `generate_helpers: true`, Dartpollo generates the document constants even when `generate_queries` is false.

## Models only

<span class="filename">build.yaml</span>

```yaml
options:
  generate_helpers: false
  generate_queries: false
```

This removes the Dartpollo import and query wrapper. Parse a data map directly:

<span class="filename">lib/main.dart</span>

```dart
final viewer = Viewer$Query.fromJson({
  'viewer': {'id': 'user-1', 'login': 'octocat'},
});
```

This mode generates no operation constants or argument classes. Your application must supply its own document and variables map.

## Client-independent documents

<span class="filename">build.yaml</span>

```yaml
options:
  generate_helpers: false
  generate_queries: true
  optimize_document_nodes: false
```

This mode generates operation documents and names:

<span class="filename">lib/__generated__/viewer.graphql.dart</span>

```dart
final VIEWER_QUERY_DOCUMENT_OPERATION_NAME = 'Viewer';
final VIEWER_QUERY_DOCUMENT = DocumentNode(/* generated AST */);
```

Keep `optimize_document_nodes` false in `0.2.0`, because of the [document limitations](../reference/generated-api/#documents-and-names).

The [`package:graphql` guide](../graphql-client/) shows how to use `document`, `operationName`, `parserFn` and typed variables.

## Dartpollo helpers

<span class="filename">build.yaml</span>

```yaml
options:
  generate_helpers: true
  generate_queries: true
```

A wrapper such as `ViewerQuery` has the `document`, `operationName`, `getVariablesMap` and `parse` members that `DartpolloClient` needs:

<span class="filename">lib/main.dart</span>

```dart
final response = await client.execute(ViewerQuery());
print(response.data?.viewer.login);
```

The [Dartpollo client guide](../dartpollo-client/) has a complete program.

## Client compatibility

Use only one runtime in a package. `graphql` 5.2.x requires `gql_dedupe_link` 2.x, and Dartpollo `0.2.0` requires 4.x, so pub cannot install both. The generator works with either client.
