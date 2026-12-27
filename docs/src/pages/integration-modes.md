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
```

This mode generates operation documents and names:

<span class="filename">lib/__generated__/viewer.graphql.dart</span>

```dart
final VIEWER_QUERY_DOCUMENT_OPERATION_NAME = 'Viewer';
final VIEWER_QUERY_DOCUMENT = DocumentNode(/* generated AST */);
```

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

One app normally needs only one client. Dartpollo `0.2.0` and older cannot be installed together with `graphql` 5.2.x, because `0.2.0` requires `gql_dedupe_link` 4.x and `graphql` requires 2.x. Later versions can be installed together with it. The generator works with either client.
