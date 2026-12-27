# Generate Dart types for one query

This example needs three files in a Dart package. The [quickstart](https://dwikyhardi.github.io/dartpollo/getting-started/) has the same query with a program that reads a response.

Add the packages:

```bash
dart pub add equatable gql json_annotation dev:build_runner dev:dartpollo_generator dev:json_serializable
```

`schema.graphql` is the schema of the server:

```graphql
type User {
  login: String!
}

type Query {
  viewer: User!
}
```

`lib/graphql/viewer.graphql` is the query:

```graphql
query Viewer {
  viewer {
    login
  }
}
```

`build.yaml` connects them:

```yaml
targets:
  $default:
    sources:
      - $package$
      - pubspec.yaml
      - lib/**
      - schema.graphql
    builders:
      dartpollo_generator|dartpollo:
        options:
          generate_helpers: false
          schema_mapping:
            - schema: schema.graphql
              queries_glob: lib/graphql/viewer.graphql
```

Generate the code:

```bash
dart run build_runner build
```

`lib/__generated__/viewer.graphql.dart` now has typed classes for the response and a `DocumentNode` for the query:

```dart
final data = Viewer$Query.fromJson({
  'viewer': {'login': 'octocat'},
});
print(data.viewer.login); // octocat
```

Larger examples are in the repository: [Pokémon](https://github.com/dwikyhardi/dartpollo/tree/main/packages/dartpollo/example/pokemon) and [GitHub](https://github.com/dwikyhardi/dartpollo/tree/main/packages/dartpollo/example/github).
