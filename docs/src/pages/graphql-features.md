---
layout: ../layouts/DocsLayout.astro
title: GraphQL features
description: Configure scalars, enums, interfaces, unions, type name fields and Dart-safe names.
---

<header class="page-lead">

# GraphQL features

Use custom scalars, enums, interfaces and unions in generated Dart code.

</header>

## Built-in scalars

These scalars need no configuration:

| GraphQL scalar | Generated Dart type |
|---|---|
| `Boolean` | `bool` |
| `Float` | `double` |
| `ID` | `String` |
| `UUID` | `String` |
| `JSONString` | `String` |
| `Int` | `int` |
| `GenericScalar` | `Object`, any JSON value |
| `String` | `String` |

Add a mapping for any other scalar that your operations use.

## Custom scalars and parsers

A custom scalar needs a Dart type and functions to convert it to and from JSON. This example wraps a string as `AccountId`.

Add the scalar declaration to your SDL and extend the quickstart's `User` definition:

```graphql
scalar AccountId

type User {
  id: ID!
  login: String!
  accountId: AccountId!
  linkedIds: [AccountId]
}
```

Then create the operation file:

<span class="filename">lib/graphql/accounts.graphql</span>

```graphql
query Accounts {
  viewer { accountId linkedIds }
}
```

Add this under the builder's `options`. Replace `dartpollo_developer_guide` with your package name:

<span class="filename">build.yaml</span>

```yaml
scalar_mapping:
  - graphql_type: AccountId
    dart_type:
      name: AccountId
      imports:
        - package:dartpollo_developer_guide/graphql/account_id.dart
    custom_parser_import: package:dartpollo_developer_guide/graphql/account_id.dart
```

<span class="filename">lib/graphql/account_id.dart</span>

<!-- example: lib/graphql/account_id.dart -->
```dart
class AccountId {
  const AccountId(this.value);

  final String value;
}

AccountId fromGraphQLAccountIdToDartAccountId(String value) => AccountId(value);

String fromDartAccountIdToGraphQLAccountId(AccountId value) => value.value;

List<AccountId?>?
fromGraphQLListNullableAccountIdNullableToDartListNullableAccountIdNullable(
  List<Object?>? values,
) => values
    ?.map((value) => value == null ? null : AccountId(value as String))
    .toList();

List<String?>?
fromDartListNullableAccountIdNullableToGraphQLListNullableAccountIdNullable(
  List<AccountId?>? values,
) => values?.map((value) => value?.value).toList();
```

The generator derives converter names from the type, list structure and nullability. `AccountId!` uses the first pair above, and `[AccountId]` uses the second pair. Write functions for each combination that your operations use.

Map `lib/graphql/accounts.graphql` in `build.yaml` and rebuild. The generated model then parses and serializes the scalar:

```dart
final data = Accounts$Query.fromJson({
  'viewer': {
    'accountId': 'account-1',
    'linkedIds': ['account-2', null],
  },
});
print(data.viewer.accountId.value); // account-1
final json = data.toJson(); // restores the original string values and nulls
```

The converters keep null lists and null items. Add format validation if your API requires it. The [example project](../examples/#offline-developer-recipes) includes round-trip tests.

## Enums and unknown values

By default, GraphQL enums become Dart enums. Each generated enum also has the value `unknown`, with the JSON value `UNKNOWN`. When the server returns a value that your generated code does not have yet, the code reads it as `unknown` instead of failing.

For example, a response value of `"FUTURE_VALUE"` becomes `Visibility.unknown`. Handle that value when you read responses. For inputs, send a value your schema accepts, such as `Visibility.public` (`"PUBLIC"`).

To generate strings instead of enum types, set:

<span class="filename">build.yaml</span>

```yaml
options:
  convert_enum_to_string: true
```

This top-level setting applies to every mapping.

## Interfaces and unions

Select `__typename`, so that the generated code can choose the class for each result:

<span class="filename">lib/graphql/search_repositories.graphql</span>

```graphql
search(query: $query, type: REPOSITORY, first: 10) {
  nodes {
    __typename
    ... on Repository {
      nameWithOwner
    }
  }
}
```

Set `append_type_name: true` to add `__typename` automatically. Set `type_name_field` only if your API uses another field for the type name.

### Read concrete results

For the example project's `Search` query, select repository results with `whereType`:

```dart
final names = (data.search ?? [])
    .whereType<Search$Query$SearchResult$Repository>()
    .map((repository) => repository.name)
    .toList();
```

`data` is a `Search$Query`. `?? []` handles a null list, and `whereType` leaves out null items and other result types. Use the concrete class name from your generated code. See the [GitHub example](../guides/github/#understand-union-dispatch) for a nested union selection.

## Dart-safe names

Dartpollo converts GraphQL names to valid Dart names. When the name of a field is a Dart keyword, the generated property gets another name, and its `JsonKey` keeps the name used in JSON. An alias replaces the field name in the names of properties and classes.

The names of nested classes depend on `naming_scheme`. With the default, `pathedWithTypes`, duplicate names are less likely. `simple` gives shorter names, but the build stops with a `DuplicatedClassesException` when different selections get the same class name.

Continue with [multiple schemas](../multiple-schemas/), or look up names in the [generated API reference](../reference/generated-api/) and errors in [troubleshooting](../troubleshooting/).
