# Dartpollo

[Documentation](https://dwikyhardi.github.io/dartpollo/) · [Getting started](https://dwikyhardi.github.io/dartpollo/getting-started/)

Dartpollo generates typed Dart models and operation documents from local GraphQL SDL and operations. Use the generated code with a compatible GraphQL client of your choice, or add the optional Dartpollo runtime and its whole-operation cache.

## Packages

| Package | Purpose |
|---|---|
| [dartpollo_generator](packages/dartpollo_generator/) | build_runner generator for response and input types, enums, fragments and documents |
| [dartpollo_annotation](packages/dartpollo_annotation/) | Configuration, query and response types that the generator and the runtime share |
| [dartpollo](packages/dartpollo/) | Optional runtime built on Dio and gql_link, with a whole-operation cache |
| [dartpollo_mock](packages/dartpollo_mock/) | Mock GraphQL server and test link, made from a schema |

## Start with generated types

The [complete quickstart](https://dwikyhardi.github.io/dartpollo/getting-started/) creates five files, generates the serializers and prints `octocat` without a token or a GraphQL server.

The quickstart and the developer guide recipes are tested against the published `dartpollo_generator` `0.2.0`, which needs Dart `^3.10.0`.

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

In `build.yaml`, set `generate_helpers: false`, `generate_queries: true` and `optimize_document_nodes: false`. Give the exact path of each operation file, so that you know where the output goes. Then run:

```bash
dart pub get
dart run build_runner build
dart run lib/main.dart
```

Choose [package:graphql](https://dwikyhardi.github.io/dartpollo/graphql-client/) or the [Dartpollo runtime](https://dwikyhardi.github.io/dartpollo/dartpollo-client/) as your client. Do not install both in one package, because the documented versions have incompatible link dependencies. Create the Dartpollo client with `DartpolloClient(endpoint)` or `DartpolloClient.fromLink(link)`.

## Examples and maintenance

- [Playground](https://dwikyhardi.github.io/dartpollo/playground/): edit a schema, operations and options in the browser and see the generated Dart.
- [Offline developer recipes](docs/examples/developer-guide/): nested inputs, enums, unions, custom scalars and tests with fake links. They use the published packages.
- [Pokémon](packages/dartpollo/example/pokemon/): a local SDL file and a public endpoint that needs no token. It uses the packages in this checkout.
- [GitHub](packages/dartpollo/example/github/): schema preparation, authentication and concrete union results. It uses the packages in this checkout.
- [Configuration and upgrades](https://dwikyhardi.github.io/dartpollo/configuration/): schema refresh, regeneration, releases, upgrades and setup with an unreleased checkout.

## Development

The root workspace requires Dart `^3.12.1`, and CI uses Dart 3.14.0. The published packages declare `^3.10.0`. Pub selects dependencies that work with the installed SDK.

```bash
dart pub get
dart run melos bootstrap
dart run melos exec --concurrency=1 -- dart test
dart run melos exec --concurrency=3 -- dart analyze --fatal-infos
dart format packages/
```

Run the [documentation checks](docs/examples/developer-guide/README.md#documentation-checks) before changing examples. The license is in [LICENSE](LICENSE).
