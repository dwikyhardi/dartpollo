# Examples

[Documentation](https://dwikyhardi.github.io/dartpollo/) · [Getting started](https://dwikyhardi.github.io/dartpollo/getting-started/)

This folder contains two examples that use dartpollo.

## [pokemon](./pokemon)

This example uses the [Pokémon GraphQL API](https://graphql-pokemon2.vercel.app/). It generates types from a schema and runs two queries.

See the [pokemon README](./pokemon/README.md) for setup instructions.

## [github](./github)

This example uses the [GitHub GraphQL API](https://docs.github.com/en/graphql) and needs a GitHub personal access token. Its `build.yaml` maps the scalars `GitObjectID`, `URI`, `GitRefname` and `DateTime` to Dart types.

See the [github README](./github/README.md) for setup instructions.
