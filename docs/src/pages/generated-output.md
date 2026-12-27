---
layout: ../layouts/DocsLayout.astro
title: Generated output
description: Read generated response models, arguments, serializers, documents, helpers, and output paths.
---

<header class="page-lead">

# Generated output

See how operation fields become Dart models, variables and documents.

</header>

## Response models follow the selection

<span class="filename">lib/graphql/viewer.graphql</span>

```graphql
query Viewer {
  viewer {
    login
  }
}
```

This query generates `Viewer$Query`. By default, the name of a nested class includes the names of its parent types.

<span class="filename">lib/main.dart</span>

```dart
final data = Viewer$Query.fromJson(json);
print(data.viewer.login);
final roundTrip = data.toJson();
```

Response classes have `fromJson` and `toJson`, and Equatable compares them by value.

## Nullability follows the schema

- GraphQL non-null fields become required, non-null Dart fields.
- Nullable fields become nullable Dart fields.
- A list and its items have separate nullability.
- GraphQL non-null input values become required named constructor parameters.

<span class="filename">schema.graphql</span>

```graphql
type Query {
  names: [String!]!
  nicknames: [String]
}
```

The generated type is `List<String>` for `names` and `List<String?>?` for `nicknames`.

## Aliases become Dart names

The Pokémon `big_query` aliases a selected Pokémon as `charmander`:

<span class="filename">big_query.query.graphql</span>

```graphql
charmander: pokemon(name: "Charmander") {
  name
}
```

The response property has the name of the alias, so your code reads `data.charmander`. When two generated classes would get the same name, an alias gives one of them another name. The query still selects the same field.

## Arguments and constants

With `generate_queries: true`, the GitHub output includes:

- `SearchRepositoriesArguments` for the variables
- `SEARCH_REPOSITORIES_QUERY_DOCUMENT` for the document
- `SEARCH_REPOSITORIES_QUERY_DOCUMENT_OPERATION_NAME` for the operation name

<span class="filename">lib/main.dart</span>

```dart
final variables = SearchRepositoriesArguments(query: 'flutter');
final document = SEARCH_REPOSITORIES_QUERY_DOCUMENT;
```

The document is already a `DocumentNode`, so do not wrap it with `gql()`.

## Optional wrappers

With helpers enabled, classes such as `ViewerQuery` extend `GraphQLQuery`. They contain the document, operation name, variables and parser for the Dartpollo client.

<span class="filename">lib/main.dart</span>

```dart
final response = await client.execute(
  SearchRepositoriesQuery(
    variables: SearchRepositoriesArguments(query: 'flutter'),
  ),
);
```

## Regenerate after changes

Edit your schema, operations or configuration, then rerun `build_runner`. It rewrites the `.graphql.dart` models and documents and the `.graphql.g.dart` serializers.

Continue with [fragments](../fragments/) and [GraphQL features](../graphql-features/). The [generated API reference](../reference/generated-api/) lists the naming patterns.
