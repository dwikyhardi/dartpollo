## 0.3.0-alpha.2

- **Behavior change:** a field with `@include` or `@skip` is nullable, also when its type in the schema is non-null. Parsing a response without the field threw an error. Build your code again and handle null. A custom scalar with its own parser then uses the parser functions for the nullable type
- An object that is selected several times under different conditions has nullable fields where one of the conditions can leave them out

## 0.3.0-alpha.1

- **Breaking:** the package needs Dart `^3.12.0`. On Dart 3.10, pub picks a version of `json_serializable` that does not compile
- **Breaking:** the option `optimize_document_nodes` is gone. With `true`, the documents had null instead of inline enum values and lost directives such as `@include`. The generator ignores the option now, so an old `build.yaml` still works. Remove the option and build again
- **Breaking:** `generateQuerySpec`, `generateLibrarySpec` and `writeLibraryDefinitionToBuffer` no longer take the option or a `GeneratorOptions`
- **Breaking:** generated classes mix in `Equatable` instead of `EquatableMixin`, which equatable 3 removed. The packages accept equatable 2.1 and 3, no longer 2.0. Build your code again before you move to equatable 3. A class, enum or input type with the name `Equatable` becomes `Kw$Equatable`
- The package now works with `build` 5 and `gql_code_builder` 0.15
- The package has an example

## 0.2.0

- **Breaking:** library code that no build uses is removed. `build.yaml` options and the names of generated classes do not change. Only code that imports these files of `package:dartpollo_generator` is affected:
  - The files in `context/`, `optimization/streaming_file_processor.dart`, and all of `visitor/` except `canonical_visitor.dart`, `generator_visitor.dart`, `type_definition_node_visitor.dart` and `typed_fragment_expander.dart`
  - `BatchedASTProcessor` only has `processBatch` and `processFragmentsBatch`, and keeps no results between calls. Its caches, metrics, deferred work and three of its four error classes are gone
  - `GraphQLQueryBuilder` is a `Builder`, no longer a `SharedPartBuilder`, without `getPerformanceStats` and `clearAllCaches`. The package no longer depends on `source_gen` and `pub_semver`
  - `ClassGenerator` only has `createClassProperty`, `FragmentProcessor` only `extractFragments`, and `FileService` only `extractBasename`. Use `package:path` for paths
  - `generateDefinitions` is a method of `GenerationService` only. `writeLibraryForwarder`, `QueryGlobsOutputException`, `SchemaService.validateSchema` and `SchemaService.getTypeByName`, `ClassDefinition.implementations`, `ClassProperty.copyWith` and parameters that no caller used, such as `markAsUsed`, are gone. `Context` no longer takes `schema`, `GenerationService` no longer takes `fileService`, and `GeneratorVisitor.selectionSetNode` is gone. Remove them from your calls
- **Breaking:** with `convert_enum_to_string`, a list of a non-null enum has non-null items, as in the schema: `[Color!]` is `List<String>?`. It was `List<String?>?`. This changes fields, input fields and variables. Remove the null checks on the items, and do not pass a `List<String?>` to such a variable. `[Color]` is still `List<String?>?`
- `fromJson` of a generated arguments class no longer has `@override`, which it never did

## 0.1.0-alpha.10

- **Behavior change:** `append_type_name` adds the type name field to nested selections again, not only to the root of an operation or fragment. Unions and interfaces inside a query no longer need a `__typename` of their own. Expect the field in more requests and generated classes
- `append_type_name` no longer adds the type name field to the root of a subscription. GraphQL does not allow it there, so servers refused the subscription
- A root type that is declared in `extend schema { ... }` is now found
- The fields, interfaces and union members that `extend type`, `extend interface` and `extend union` add are now found. A query with such a field stopped the build
- `append_type_name` no longer removes an aliased type name field, such as `kind: __typename`. The generated class has a field for the alias
- With `convert_enum_to_string`, an enum field of an input type is sent under its GraphQL name, also when the Dart name differs, such as `user_role` and `new`. Before, the server got the Dart name
- Two results of a union or an interface are equal only when the fields selected outside the inline fragments, such as `id`, are equal too
- A named fragment on a union or an interface can now contain inline fragments, such as `fragment F on U { __typename ... on A { id } }`. Before, the generated code did not compile. The classes are the same as with the inline fragments written in the query
- An unnamed operation found by a wildcard `queries_glob` gets its class names from its own file. They came from the glob, as in `class **$Query`, which is not valid Dart
- The fields of an inline fragment on the type of the field itself, such as `user { id ... on User { name } }`, are in the generated class. They were missing. The same is true for an interface that the type implements, as in `... on Node { id }`, and for an inline fragment without a type, as in `... @include(if: $x) { name }`, which stopped the build. When `@include` or `@skip` can leave out such a field, it is nullable. The document that is sent names the type, as in `... on User @include(if: $x) { name }`, because `package:gql` cannot print an inline fragment without it
- **Behavior change:** the fields above can give two classes one name, as in `{ user { id ... on User { name } } users { id } }`. The build now stops with "Two classes were generated with the same name". It dropped `name` before. Use an alias or `naming_scheme: pathedWithFields`
- An inline fragment on an interface applies to each type of a union or an interface that implements it. The types that get only these fields share one class, such as `Q$Query$U$Node`, except with `naming_scheme: simple`, or when a field beside the fragment needs that name or is selected in the fragment too, or when the fragment has a field that the interface lacks. No result ever had that class, or it did not exist
- A class inside an inline fragment, or inside a named fragment, has the fields of all nested fragments. `... on A { ...X }` missed the fields of a fragment that `X` spreads
- An alias of the type name, such as `kind: __typename`, is a field of the generated class under the alias. It was always null, because the class read `__typename`. A union or an interface that has the type name only under an alias uses the alias to choose the class
- `type_name_field` also chooses the class of a union or an interface. The generated code read `__typename` and did not compile
- A field that is a list of lists of an enum generates code that compiles. With `convert_enum_to_string`, fields and variables that are lists of lists keep their depth: `[[Color!]!]` is `List<List<String>>?`. It was `List<String?>?`, which could not read the response
- With `convert_enum_to_string`, deprecated enum fields have their `@Deprecated` annotation
- A field, an input field or a variable with the name of a member of the generated class, such as `props`, `toJson`, `hashCode` or `stringify`, gets the prefix `kw$`, like Dart keywords. The generated code did not compile, except for `stringify: Boolean`, `hashCode: Int!`, and `override` in a named fragment. **Behavior change:** these three have the prefix now too
- **Behavior change:** a field keeps all underscores at its end. The Dart name of `foo__` is `foo__`. It was `foo_`, so a class with both `foo_` and `foo__` did not compile
- Enum values that become the name of an enum member, such as `INDEX` and `VALUES`, get the prefix `kw$`. Values that differ only in case, such as `foo` and `FOO`, keep their case. An enum can have the value `unknown`, or a deprecated `UNKNOWN`. The generated code did not compile
- An enum or an input type with the name `Function`, or an object type with that name and `naming_scheme: simple`, becomes `Kw$Function`. The generated code did not compile
- A query and a mutation can have the same name and both have variables. The arguments class of the mutation is then `FooMutationArguments`. Both were `FooArguments`, which did not compile
- With `optimize_document_nodes`, an operation can contain an empty object, such as `f(filter: {})`. The first use of the document threw an error
- An operation without a name is sent under the name that its classes have, which comes from the file name: `query { f }` in `viewer.graphql` is sent as `query viewer { f }`. Before, only the request had that name, so servers answered that the operation is unknown
- When `schema` is a glob, the files it matches form one schema. Only the first file was read
- The build stops with a clear message when no file of a `queries_glob` has an operation, as the documentation says. It wrote a library that does not compile
- `generateDefinitions` throws its errors when it is called, as a `GenerationProcessError`. They came while the caller read the result
- The build stops with a clear message when a query selects an object field without its fields, or when a variable or an input type has an output type. It wrote code that uses classes that do not exist
- A syntax error after an escaped backslash or in an indented block string has the right column, and shows the line as it is in the file
- The build prints one warning with the `schema_mapping` entries that still have `output`. That option has no effect: the path comes from `queries_glob`

## 0.1.0-alpha.9

- A non-null variable with a default value, such as `$x: Int! = 1`, is now optional in the generated arguments, as the GraphQL spec says. Its field is nullable and left out of the variables when it is null, so the server uses the default
- **Behavior change:** a nullable variable with a default value, such as `$first: Int = 20`, is now left out of the request when the caller leaves it unset, so the server uses the default of the query instead of null. Its type and constructor do not change, and it cannot be sent as an explicit null. Variables declared `= null`, and variables without a default, behave as before
- Text in a schema or an operation now has the value the GraphQL spec gives it. `gql` 1.0.1 read an escaped backslash before `u0041`, as in `"\\u0041"`, as `A`, and removed the indentation of a block string from its first line too

## 0.1.0-alpha.8

- **Security:** text from a schema or an operation can no longer become code in the generated Dart. Deprecation reasons and text values were not fully escaped. Update before you generate code from a schema you do not control.
- Text values with a quote, a backslash or a line break are now sent as valid GraphQL with the same value. Before, `printNode` of `gql`, which `HttpLink` and `DioLink` use, wrote them without escapes, so the server got a syntax error or a different text. Generated documents now hold each text value with its GraphQL escapes, and block strings become normal strings with the same value
- With `optimize_document_nodes`, a variable with a text default no longer generates code that does not compile
- With `append_type_name`, `build_runner watch` no longer keeps an outdated document after a change of only arguments, variables or directives
- `build_runner watch` no longer keeps outdated output after a change only in a file of the top-level `fragments_glob`
- Faster builds for many operations on a large schema
- Bumped `dartpollo_annotation` to `^0.1.0-alpha.8`, which reads a `dart_type` without `imports`

## 0.1.0-alpha.7

- Link the documentation website from package metadata and the README
- Clarify installation and usage instructions (no package API changes)
- Bumped `dartpollo_annotation` to `^0.1.0-alpha.7`

## 0.1.0-alpha.6

- Loosened `gql_code_builder` constraint to `^0.13.4` (was pinned to `0.13.4`) so it can be used alongside other packages depending on `gql_code_builder`

## 0.1.0-alpha.4

- Raised minimum Dart SDK constraint to `^3.10.0`
- Bumped `build` to `^4.0.6`, `dart_style` to `^3.1.7`, `source_gen` to `^4.2.3`, and `json_annotation` to `^4.12.0`
- Pinned `gql_code_builder` to `0.13.4`
- Bumped dev dependencies: `build_test` to `^3.5.15`, `pedantic_mono` to `^1.35.0`, `test` to `^1.31.1`

## 0.1.0-alpha.3

- Emit Freezed-style headers in generated code: `// coverage:ignore-file`, `// ignore_for_file: type=lint` with the freezed lint list, so consumers don't see lints or coverage hits on generated files
- Append `// dart format off` (dart_style 2.3.7+) to generated files so `dart format` becomes a no-op on generator output (matches `freezed`)
- Dropped unused workspace dependencies from `pubspec.yaml`
- Bumped `dartpollo_annotation` constraint to `^0.1.0-alpha.3`
- Reformatted `print_helpers_test` for consistent readability; scoped `dart format` script to `packages/`
- Aligned package version with `dartpollo` and `dartpollo_annotation` (skipped `alpha.2`)

## 0.1.0-alpha.1

- Initial release as standalone package
- Code generator extracted from `dartpollo` monolith
- Generates Dart types from GraphQL schema files (SDL)
- Auto-generates output paths (no `output` config needed)
- Supports fragments, mutations, subscriptions, custom scalars
