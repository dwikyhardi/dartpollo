---
layout: ../../layouts/DocsLayout.astro
title: Generated API
description: Naming patterns for generated models, arguments, constants, helpers, fragments, and serializers.
---

<header class="page-lead">

# Generated API

Look up generated class names, operation constants and helper methods.

</header>

## Names for an operation

Give every operation a name, because the generated names come from it.

| GraphQL part | Example of a generated name | Generated when |
|---|---|---|
| Query response | `Viewer$Query` | Always |
| Variables | `SearchRepositoriesArguments` | The operation has variables, and `generate_queries` or helpers are enabled |
| Document | `VIEWER_QUERY_DOCUMENT` | `generate_queries` or helpers enabled |
| Operation name | `VIEWER_QUERY_DOCUMENT_OPERATION_NAME` | `generate_queries` or helpers enabled |
| Dartpollo query helper | `ViewerQuery` | `generate_helpers: true` |
| Dartpollo query helper with variables | `SearchRepositoriesQuery` | `generate_helpers: true` |

<span class="filename">lib/graphql/viewer.graphql</span>

```graphql
query Viewer {
  viewer { login }
}
```

<span class="filename">lib/main.dart</span>

```dart
final data = Viewer$Query.fromJson(json);
final document = VIEWER_QUERY_DOCUMENT;
final name = VIEWER_QUERY_DOCUMENT_OPERATION_NAME;
final query = ViewerQuery();
```

An anonymous operation gets the name of its file, also in the document that is sent.

## Response and nested models

Response classes contain the fields selected by the operation. The names of nested classes depend on `naming_scheme`, aliases and the parent type path.

A non-null GraphQL field is required and non-null in Dart, and a nullable field is nullable. A list and its items have separate nullability.

## Arguments and inputs

The variables become an arguments class with named parameters:

<span class="filename">lib/main.dart</span>

```dart
final variables = SearchRepositoriesArguments(query: 'flutter');
final json = variables.toJson();
```

A non-null variable is required unless the operation gives it a default. A variable with a default is optional, and `toJson` leaves it out when unset, so the server applies the default. A nullable variable without a default serializes as explicit null when omitted, with the default serializer settings.

Input fields keep their schema types. A non-null input field is required even when the schema gives it a default. See [variables and defaults](../../operations-and-variables/#omission-null-and-defaults).

The library also contains the input types and enums that the variables use. Response and argument classes have `fromJson`, `toJson` and value equality.

## Documents and names

`VIEWER_QUERY_DOCUMENT` is already a `DocumentNode`. Pass it directly to a client that accepts one, without `gql()`. When a document has or may get several operations, also pass the operation-name constant.

The documents keep inline enum values and directives such as `@include` and `@skip`. A field with such a directive, or in an inline fragment with one, is nullable in Dart, also when its type in the schema is non-null. It stays non-null when the operation also selects it without a directive.

A directive on the spread of a named fragment, such as `...UserFields @include(if: $full)`, does not change the types. Use an inline fragment around the spread instead: `... @include(if: $full) { ...UserFields }`.

## Dartpollo helpers

Generated helpers extend `GraphQLQuery<Response, Variables>` and have these members:

| Member | Purpose |
|---|---|
| `document` | The generated operation document |
| `operationName` | The name of the operation |
| `variables` | The typed arguments, if the operation has variables |
| `getVariablesMap()` | The variables as a JSON map |
| `parse(json)` | Parses response data into the generated class |

Mutation and subscription helpers have the same members. Their names end in `Mutation` and `Subscription`.

## Fragments, enums and JSON names

A fragment becomes a mixin named `<FragmentName>Mixin`, for example `UserIdentityMixin`. An operation document contains only the fragments that the operation uses, directly or through another fragment.

Each generated enum also has the value `unknown`, with the JSON value `UNKNOWN`. With `convert_enum_to_string`, Dartpollo generates strings and no enums.

When the name of a field is a Dart keyword, the generated property gets another name, and its `JsonKey` keeps the name used in JSON. An alias replaces the field name in the names of properties and classes.

## Serialization files and imports

The `.graphql.dart` library has a `.graphql.g.dart` part, which `json_serializable` writes. The generated code imports `equatable`, `gql` and `json_annotation`, so add them to your dependencies.

Do not edit generated files. Build again after you change the schema, operations or options. [Generated output](../../generated-output/) explains the generated code with examples, and [generator options](../generator-options/) lists the settings.
