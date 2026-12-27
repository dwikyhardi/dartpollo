# GitHub example

[Documentation](https://dwikyhardi.github.io/dartpollo/) · [Getting started](https://dwikyhardi.github.io/dartpollo/getting-started/)

This dartpollo example uses the [GitHub GraphQL API](https://docs.github.com/en/graphql).

## Prerequisites

- Dart SDK `^3.10.0` for this example, and `^3.12.1` for the root workspace
- A [GitHub personal access token](https://github.com/settings/tokens) that can read the repositories you query

The example uses the runtime, generator and annotation packages in this checkout. For an example with the published packages, see the [developer guide package](../../../../docs/examples/developer-guide/).

## Setup

1. Install the dependencies:

```bash
dart pub get
```

2. Fetch the GitHub GraphQL schema.

The schema is not in this repository. The fetch tool needs the dependencies of the root workspace, so first run `dart pub get` in the repository root with Dart `^3.12.1`. Export `GITHUB_TOKEN`, then run this command from the example directory:

```bash
dart run ../../../../tool/fetch_schema.dart \
  -e https://api.github.com/graphql \
  -o github.schema.graphql \
  -a "Bearer $GITHUB_TOKEN"
```

You can also download it from the [GitHub GraphQL API public schema](https://docs.github.com/en/graphql/overview/public-schema) and save it as `github.schema.graphql` in this directory.

3. Generate the GraphQL types:

```bash
dart run build_runner build --delete-conflicting-outputs
```

4. Set your GitHub token and run the example:

```bash
export GITHUB_TOKEN=your_token_here
dart run lib/main.dart
```

The example searches GitHub repositories for "flutter" and prints their names.

## Configuration

[`build.yaml`](build.yaml) has the generator configuration. It maps the scalars `GitObjectID`, `URI`, `GitRefname` and `DateTime` to Dart types.

The [dartpollo_generator README](../../../dartpollo_generator/README.md) lists all options.
