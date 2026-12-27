# Pokémon example

[Documentation](https://dwikyhardi.github.io/dartpollo/) · [Getting started](https://dwikyhardi.github.io/dartpollo/getting-started/)

This dartpollo example uses the [Pokémon GraphQL API](https://graphql-pokemon2.vercel.app).

It needs Dart `^3.10.0` and a checkout of this repository. The override of the annotation package keeps all local packages on the same revision. The example calls a public endpoint. For tests that do not need a network, see the [developer guide package](../../../../docs/examples/developer-guide/).

## Setup

1. Install the dependencies:

```bash
dart pub get
```

2. Generate the GraphQL types:

```bash
dart run build_runner build --delete-conflicting-outputs
```

3. Run the example:

```bash
dart run lib/main.dart
```

The example sends a simple query and a larger query with variables, and prints the results.

## Configuration

[`build.yaml`](build.yaml) has the generator configuration:

- `schema_mapping` has one entry for each of `simple_query`, `big_query`, `fragment_query` and `fragments_glob`.
- The top-level `fragments_glob` option finds the fragments that the queries share.
- `optimize_document_nodes: false` keeps enum values and directives in the documents.
