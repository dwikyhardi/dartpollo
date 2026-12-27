# dartpollo_mock

[Documentation](https://dwikyhardi.github.io/dartpollo/mock-server/)

A GraphQL mock server for Dart and Flutter. Give it a schema and get a working fake API with realistic data. Use it to build an app before its backend exists, and to test loading, empty and error states.

- **One command** starts the API from an SDL file or an introspection JSON file.
- **A link for tests** answers the same operations without a server, port or network.
- **Failure controls** make answers slow, wrong, empty or partial.
- **Mutations are remembered**, so a new review shows up in the next query.
- **File uploads** work as in a real API. Files are measured, not kept.
- **A control page** switches failures on and off, edits data and shows recent requests. Without a schema, it asks for one or reads it from a GraphQL server.
- **Executables** for macOS, Windows and Linux run without Dart.

It is written in Dart and does not need Node. Subscriptions are not supported and return an error that says so.

It is a tool for your own computer while you develop. Never put it on the internet, because it has no password.

## Quick start

```yaml
dev_dependencies:
  dartpollo_mock: ^0.3.0-alpha.1
```

```bash
dart pub get
dart run dartpollo_mock
```

Without arguments, the command finds the schema in the current folder: `schema` in `dartpollo_mock.yaml`, the first schema in the `build.yaml` of a Dartpollo project, or a file named `schema.graphql`, `schema.graphqls`, `schema.json` or `introspection.json`. Without one, it starts anyway when you run it in a terminal, and the control page asks for it.

The command prints the address, which is `http://127.0.0.1:4000/graphql`, and opens the control page in the browser. It uses the next free port when 4000 is taken. It also lists what each mutation changes, and the mutations it did not understand. It reloads when the schema or the settings change.

`--no-open` or `DARTPOLLO_MOCK_OPEN=false` keeps the browser closed, unless `--open` is given. Scripts and CI never open it.

Only your own computer can reach the server. `--lan` lets a phone on the same Wi-Fi reach it too, and prints the address to use on the phone. The control page always opens only on your computer.

In a browser, only pages on your own computer may use the server, such as `http://localhost:3000`. Other web apps must be listed under `origins`, as the [documentation](https://dwikyhardi.github.io/dartpollo/mock-server/#web-apps) shows.

Write a settings file with comments for your schema:

```bash
dart run dartpollo_mock init schema.graphql
```

## Without Dart

Download the zip for your computer from the [releases](https://github.com/dwikyhardi/dartpollo/releases), such as `dartpollo_mock-macos-arm64.zip`. Unzip it, put `dartpollo_mock` in the folder with your schema, and open it. [Start without Dart](https://dwikyhardi.github.io/dartpollo/mock-server-without-dart/) shows what to do when macOS or Windows warns you about the file.

## In tests

```dart
import 'dart:io';

import 'package:dartpollo/dartpollo.dart';
import 'package:dartpollo_mock/dartpollo_mock.dart';
import 'package:shop/__generated__/products.graphql.dart';
import 'package:test/test.dart';

void main() {
  // Reading the schema once is enough for all tests.
  final api = MockApi(File('schema.graphql').readAsStringSync());
  late MockLink mock;
  late DartpolloClient client;

  setUp(() {
    mock = api.link(); // New data, failures and requests for each test.
    client = DartpolloClient.fromLink(mock);
  });

  test('shows an error', () async {
    mock.fail(const MockFailure(operation: 'Products', error: 'Try later'));

    final response = await client.execute(ProductsQuery());

    expect(response.errors!.single.message, 'Try later');
    expect(mock.requestsOf('Products'), hasLength(1));
  });
}
```

`MockLink` is a `gql_link` link, so it works with every client that takes one. `package:dartpollo_mock/dartpollo_mock.dart` does not import `dart:io`, so it also works in Flutter and web tests.

The [example](example/) has generated types, an app and tests. The [documentation](https://dwikyhardi.github.io/dartpollo/mock-server/) describes all settings, the control API, and the setup for phones and emulators.

## Limits of this version

- No subscriptions, batched operations, `@defer` or `@stream`.
- The content of uploaded files is dropped, so image addresses stay made up.
- Arguments that sort a list, and range arguments such as `minPrice`, have no effect.
- A mutation that changes several objects at once is listed as not recognised.

## Differences from graphql-js

The tests compare this package with `graphql-js` 17.1.0, the reference implementation. The same schemas, operations and data must give the same results. These differences are known:

- The text of syntax errors is different. The parser also accepts empty `()` and does not read `\u{...}`.
- Directives on directive definitions and on fragment variables are not read.
- Some validation errors have no location, or point to a name near the problem, such as the name of an argument instead of its value.
- Fields that conflict with each other can be reported in another order or number. When two fragments have one name, an extra error can appear.
- The check of the schema is less strict. A default value that does not fit its type is used as written, and type definitions inside an operation are refused without being checked.
- Introspection can list types in another order.
- A fixed value for an interface or union without `__typename` gives another message, which says how to fix it.
- Subscriptions are refused, so the rule that they have one field is not checked.
- Errors from `MockLink` have no line numbers for generated operations, because those do not keep them.
