## 0.3.0-alpha.1

- **Breaking:** the package needs Dart `^3.12.0`, like the generator
- **Breaking:** `DocumentNodeHelpers` and `GeneratorOptions.optimizeDocumentNodes` are gone. Build a document with the classes of `package:gql`, or read it with `parseString`
- **Breaking:** the package accepts equatable 2.1 and 3, no longer 2.0. Generated classes now use `Equatable` as the mixin, so build your code again before you move to equatable 3
- The package has an example

## 0.2.0

- **Breaking:** `DocumentNodeHelpers` no longer has `selectionSet`, `clearCache`, `cacheSize` and `getCacheStats`. It no longer keeps name nodes. Use `SelectionSetNode(selections: ...)` of `package:gql`
- **Breaking:** `GraphQLQuery` no longer has `getParameterVariablesMap`, which no generated class overrides. A class of your own that overrides it must override `getVariablesMap` instead
- **Breaking:** `GeneratorOptions`, `DartType`, `ScalarMap` and `SchemaMap` no longer have `toJson`. `copyWith` of `GeneratorOptions` only takes `schemaMapping`, and `copyWith` of `SchemaMap` only takes `convertEnumToString`

## 0.1.0-alpha.9

- An app that uses `optimize_document_nodes` and more than 1,000 different GraphQL names no longer crashes with a `ConcurrentModificationError` when it builds a query document

## 0.1.0-alpha.8

- `imports` of a `dart_type` in `build.yaml` is now optional. Before, `dart_type: {name: DateTime}` without `imports` stopped the build with a type error

## 0.1.0-alpha.7

- Link the documentation website from package metadata and the README
- Clarify installation and usage instructions (no package API changes)

## 0.1.0-alpha.6

- Version bump to keep the monorepo packages aligned (no functional changes)

## 0.1.0-alpha.4

- Raised minimum Dart SDK constraint to `^3.10.0`
- Bumped `json_annotation` to `^4.12.0`
- Bumped dev dependency `pedantic_mono` to `^1.35.0`

## 0.1.0-alpha.3

- Dropped unused workspace dependencies from `pubspec.yaml`
- Aligned package version with `dartpollo` and `dartpollo_generator` (skipped `alpha.2`)

## 0.1.0-alpha.1

- Initial release as standalone package
- Contains shared types: `GraphQLQuery`, `GraphQLResponse`, `GeneratorOptions`, `SchemaMap`, `ScalarMap`, `DartType`, `NamingScheme`
- `DocumentNodeHelpers` for runtime document manipulation
