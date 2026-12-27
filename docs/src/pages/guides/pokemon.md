---
layout: ../../layouts/DocsLayout.astro
title: Pokémon tutorial
description: Generate typed code for the Pokémon example in the repository, and run its queries.
---

<header class="page-lead">

# Pokémon tutorial

Generate and run typed Pokémon queries. The schema is in the repository, and the API needs no token.

</header>

## Prerequisites

This tutorial runs `packages/dartpollo/example/pokemon` using the local Dartpollo packages.

- Dart SDK `^3.10.0`
- A checkout of this repository
- Network access to install packages and call the public Pokémon endpoint

Start in `packages/dartpollo/example/pokemon`.

## Inspect the local schema

Open `pokemon.schema.graphql` and find the `Query` fields that the example uses, `pokemon(name:)` and `pokemons(first:)`. The builder reads this file and does not ask the server for its schema.

## Inspect the first operation

<span class="filename">graphql/simple_query.query.graphql</span>

```graphql
query simple_query {
  pokemon(name: "Charmander") {
    number
    types
  }
}
```

## Read each mapping

<span class="filename">build.yaml</span>

```yaml
options:
  optimize_document_nodes: false
  fragments_glob: graphql/**.fragment.graphql
  schema_mapping:
    - schema: pokemon.schema.graphql
      queries_glob: graphql/simple_query.query.graphql
    - schema: pokemon.schema.graphql
      queries_glob: graphql/big_query.query.graphql
    - schema: pokemon.schema.graphql
      queries_glob: graphql/fragment_query.query.graphql
    - schema: pokemon.schema.graphql
      queries_glob: graphql/fragments_glob.query.graphql
```

All four mappings use the same schema and exact operation paths. The top-level `fragments_glob` makes the fragment files available to every mapping.

Keep `optimize_document_nodes` false, because of the [document limitations](../../reference/generated-api/#documents-and-names).

## Install and generate

<span class="filename">Terminal</span>

```bash
cd packages/dartpollo/example/pokemon
dart pub get
dart run build_runner build --delete-conflicting-outputs
```

Inspect these outputs:

<span class="filename">Expected generated files</span>

```text
lib/__generated__/simple_query.graphql.dart
lib/__generated__/simple_query.graphql.g.dart
lib/__generated__/big_query.graphql.dart
lib/__generated__/big_query.graphql.g.dart
lib/__generated__/fragment_query.graphql.dart
lib/__generated__/fragment_query.graphql.g.dart
lib/__generated__/fragments_glob.graphql.dart
lib/__generated__/fragments_glob.graphql.g.dart
```

The first library contains `SimpleQuery$Query`, `SIMPLE_QUERY_QUERY_DOCUMENT`, and `SimpleQueryQuery`.

## Execute the basic query

<span class="filename">lib/main.dart</span>

```dart
final client = DartpolloClient('https://graphql-pokemon2.vercel.app');
final response = await client.execute(SimpleQueryQuery());
print(response.data?.pokemon?.number);
client.dispose();
```

Run the example:

<span class="filename">Terminal</span>

```bash
dart run lib/main.dart
```

The program prints the query response and a list of Pokémon.

## Add typed variables and aliases

<span class="filename">graphql/big_query.query.graphql</span>

```graphql
query big_query($quantity: Int!) {
  charmander: pokemon(name: "Charmander") {
    number
    types
  }
  pokemons(first: $quantity) {
    number
    name
  }
}
```

Set the required variable with the generated arguments class:

<span class="filename">lib/main.dart</span>

```dart
final query = BigQueryQuery(
  variables: BigQueryArguments(quantity: 5),
);
final response = await client.execute(query);
print(response.data?.charmander?.number);
```

The alias `charmander` is the name of the response property. Next, read `fragment_query.query.graphql` and `fragments_glob.query.graphql`, then continue with the [fragments guide](../../fragments/).

> If the build reports missing files, check that you are in the folder of the Pokémon package. Also check that `sources` in `build.yaml` still has `graphql/**` and `pokemon.schema.graphql`. The [troubleshooting reference](../../troubleshooting/) explains the messages.
