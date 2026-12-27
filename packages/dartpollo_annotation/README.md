# dartpollo_annotation

[Documentation](https://dwikyhardi.github.io/dartpollo/) · [Getting started](https://dwikyhardi.github.io/dartpollo/getting-started/)

This package contains the types that the [dartpollo](https://pub.dev/packages/dartpollo) GraphQL client and the [dartpollo_generator](https://pub.dev/packages/dartpollo_generator) code generator share.

## Overview

The main types are:

- `GraphQLQuery` is the base class of all generated query classes.
- `GraphQLResponse` is the typed response that the client returns.
- `GeneratorOptions` holds the generator options from `build.yaml`.
- `SchemaMap`, `ScalarMap` and `DartType` hold the schema and scalar mappings from `build.yaml`.
- `DocumentNodeHelpers` has functions that build a GraphQL `DocumentNode`.

## Usage

You usually do not need to add this package yourself. It is a dependency of `dartpollo` and `dartpollo_generator`, so pub installs it with them.

If you import its types directly, add the dependency:

```yaml
dependencies:
  dartpollo_annotation: 0.2.0
```

Version `0.2.0` needs Dart `^3.10.0`. To set up the generator, follow the [complete quickstart](https://dwikyhardi.github.io/dartpollo/getting-started/).

## Why does this package exist?

The client and the generator both need these types. Because the types have their own package, the client and the generator do not depend on each other:

```
dartpollo_annotation  ← minimal shared types
       ↑         ↑
 dartpollo    dartpollo_generator
 (runtime)      (build-time)
```
