---
layout: ../layouts/DocsLayout.astro
title: Mock server
description: Turn a GraphQL schema into a working fake API for apps and tests.
---

<header class="page-lead">

# Mock server

Turn a GraphQL schema into a working fake API, for building an app before its backend exists and for testing loading, empty and error states.

</header>

> **For your own computer only.** The mock server is a tool for local development. Never put it on the internet. It has no password, and anyone who can reach it can use it.

No Dart on your computer? [Start without Dart](../mock-server-without-dart/) shows how to download the server and open it with a double-click.

## Quick start

Add the package to a Dart or Flutter project:

<span class="filename">pubspec.yaml</span>

```yaml
dev_dependencies:
  dartpollo_mock: ^0.1.0-alpha.2
```

Save a schema in the project folder. An SDL file or an introspection JSON file both work:

<span class="filename">schema.graphql</span>

```graphql
type Query {
  products(limit: Int): [Product!]!
  product(id: ID!): Product
}

type Mutation {
  addReview(productId: ID!, text: String!, rating: Int!): Review!
}

type Product {
  id: ID!
  name: String!
  price: Float!
  reviews: [Review!]!
}

type Review {
  id: ID!
  text: String!
  rating: Int!
  product: Product!
}
```

Start the server. It finds the schema by itself and opens the control page in your browser:

```bash
dart pub get
dart run dartpollo_mock
```

```text
  GraphQL           http://127.0.0.1:4000/graphql
  Control page      http://127.0.0.1:4000/control/
  Android emulator  http://10.0.2.2:4000/graphql
  Schema            schema.graphql
  Settings          none, "dartpollo_mock init schema.graphql" writes a file

Mutations that change the data:
  addReview  creates Review
```

Send a query from your app or from a second terminal:

```bash
curl http://127.0.0.1:4000/graphql \
  -H 'content-type: application/json' \
  -d '{"query": "{ products(limit: 1) { id name price } }"}'
```

```json
{"data":{"products":[{"id":"Product-1","name":"Solar Notebook","price":234.91}]}}
```

The server reloads when the schema or the settings change. If a file has a mistake, it prints the problem and the last working version keeps running.

With the [Dartpollo client](../dartpollo-client/), only the address changes: `DartpolloClient('http://127.0.0.1:4000/graphql')`.

## Start the server

`dartpollo_mock` without arguments works in most projects. It looks for a schema in the work folder, in this order:

1. `schema` in `dartpollo_mock.yaml`.
2. In the `build.yaml` of a Dartpollo project, the first `schema` under `schema_mapping` of the `dartpollo_generator|dartpollo` builder.
3. A file named `schema.graphql`, `schema.graphqls`, `schema.json` or `introspection.json`.

The work folder is the current folder. A downloaded server that starts in your home folder, as it does after a double-click on macOS, uses its own folder instead.

Without a schema, the server starts anyway when you start it yourself in a terminal, and the control page asks for one. You can choose a file, or give the address of a GraphQL server to read the schema from. Until then, the GraphQL address answers with the status 503 and the message "There is no schema yet. Open http://127.0.0.1:4000/control/ to add one." A schema file with a mistake works the same way: the control page shows the mistake, and the server uses the file once it is fixed. When `dartpollo_mock.yaml` or `build.yaml` names a schema file that is not there, or a schema file with a mistake is in the folder, the control page does not offer to add a schema, because the server would not use it. It says where the file must be instead. In CI and scripts, a missing or broken schema stops the server with a message instead. A schema that you name on the command line or in `DARTPOLLO_MOCK_SCHEMA` must work: a missing or broken one stops the server, also in a terminal. A mistake in a command option or an environment variable, such as `--port abc`, also stops it before it starts. Only the settings file and the schema can be fixed while the server waits.

The server uses port 4000. When no port is chosen and 4000 is taken, it uses the next free port and prints it. A port that you choose and that is taken stops the server with a message.

It opens the control page in your browser when all of these are true:

- It runs in a terminal, not in a script that reads its output.
- The environment variable `CI` is not set.
- `--no-open` is not given, and `DARTPOLLO_MOCK_OPEN=false` is not set. `--open` comes before `DARTPOLLO_MOCK_OPEN=false`.

So CI and scripts never open a browser. A script can wait for `http://127.0.0.1:4000/healthz`, which answers `ok` when the server runs.

| Command | Meaning |
|---|---|
| `dartpollo_mock schema.graphql` | Use this schema: one or more SDL files, or one introspection JSON file |
| `dartpollo_mock init schema.graphql` | Write a starter `dartpollo_mock.yaml`. `--force` replaces a file that exists. |
| `--settings`, `-s` | The settings file. Default `dartpollo_mock.yaml`. |
| `--port`, `-p` | Default `4000`. `0` picks any free port. |
| `--lan` | Let phones on the same network reach the server. See [Phones on the same Wi-Fi](#phones-on-the-same-wi-fi). |
| `--allow-host` | Also answer to this host name. Repeat it for more names. See [Host names](#host-names). |
| `--no-open` | Do not open the browser |
| `--seed` | A number that gives other data |
| `--version`, `--help` | Show the version or the help |

## Use it in tests

`MockLink` answers the same operations without a server, port or network. It is a `gql_link` link and does not use `dart:io`, so it works in Dart, Flutter and web tests.

This test uses the helper that `dartpollo_generator` makes for an operation with [`generate_helpers: true`](../dartpollo-client/#install):

<span class="filename">lib/graphql/products.graphql</span>

```graphql
query Products {
  products {
    id
    name
  }
}
```

<span class="filename">test/products_test.dart</span>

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

  test('shows products', () async {
    mock.update('Product', 'Product-1', {'name': 'Blue mug'});

    final response = await client.execute(ProductsQuery());

    expect(response.data!.products.first.name, 'Blue mug');
    expect(mock.requestsOf('Products'), hasLength(1));
  });

  test('shows an error', () async {
    mock.fail(const MockFailure(operation: 'Products', error: 'Try later'));

    final response = await client.execute(ProductsQuery());

    expect(response.errors!.single.message, 'Try later');
  });
}
```

| To do this | Use |
|---|---|
| Set data | `create`, `update` and `delete`, with a type and an ID |
| Look at data | `ids('Product')` and `read('Product', 'Product-1')` |
| Cause a failure | `fail(MockFailure(...))` |
| Check what was sent | `requests` and `requestsOf('Products')`, with names, variables and errors |
| Start again | `resetData()` for the data, `reset()` for everything |

A failure with a `status` throws a `ServerException`, and a `timeout` throws a `MockTimeoutException`. Delays follow the clock of the test, so `fake_async` and `tester.pump(duration)` skip them.

`MockLink` reads the operation as text, like the server does. So a test and the server store the same values, also for text with escapes such as `\n`.

All settings below also exist in Dart, with the same names: `MockApi(schema, settings: MockSettings(...))`. These differ:

- The failure setting `null` is `isNull`.
- The top-level setting `schema` is `MockServerSettings.schema`. `MockApi` gets the text of the schema instead.
- The values `$oneOf`, `$between`, `$pattern` and `$like` are `MockValue.oneOf`, `MockValue.between`, `MockValue.pattern` and `MockValue.like`.

`MockSettings.fromYaml` reads the text of a settings file. `MockValue.custom` gives a value with your own Dart function.

## Data

Values follow the names and types of fields: `email` is an email address, `price` is a price and `createdAt` is a date. Email and web addresses use domains that are reserved for examples, and phone numbers are from ranges that are reserved for fiction.

- The same seed always gives the same data, on every computer.
- An object has the same values wherever it appears. IDs look like `Product-1`, and you can look up any other ID too.
- `limit`, `first`, `after`, `offset`, `page` and similar arguments page through a list. Relay connections work.
- Arguments with the name of a field, such as `stock: LOW`, filter a list. `search` and `query` search the texts. Filter objects such as `{price: {gt: 10}}` work too.
- Arguments that sort a list, and range arguments such as `minPrice`, have no effect.

A custom scalar with a known name, such as `DateTime` or `URL`, gets a fitting value. For another one, the field returns an error that says how to add a rule.

## Settings

Write a file that fits your schema, then edit it:

```bash
dart run dartpollo_mock init schema.graphql
dart run dartpollo_mock
```

The command reads `dartpollo_mock.yaml` from the work folder, or the file after `--settings`. Every entry is optional. A wrong name or value gives a message with the line and, if possible, the right name.

<span class="filename">dartpollo_mock.yaml</span>

```yaml
schema: schema.graphql # Or a list of files.
seed: 1
now: 2026-01-01 # Dates are generated around this day.
nullChance: 0.1 # The share of nullable fields that are null.

scalars:
  Money: {$pattern: "##.50"}

types:
  Product:
    count: 12
    fields:
      price: {$between: [4.5, 80.0]}
    records:
      - {id: blue-mug, name: Blue mug, price: 12.5}

operations:
  Products: # Fixed data for the operation with this name.
    products:
      - {id: blue-mug}

mutations:
  addReview: {action: create, type: Review}

failures:
  - {name: Slow network, delay: 2s, enabled: false}
```

### Values

| Value | Result |
|---|---|
| `Blue mug`, `12.5`, `null` | Always this value |
| `{$oneOf: [red, blue]}` | One of these |
| `{$between: [1, 5]}` | A number from 1 to 5 |
| `{$pattern: "AB-##-??"}` | `#` becomes a digit and `?` a letter |
| `{$like: email}` | A known kind of value |

<details>
<summary>All kinds for <code>$like</code></summary>

`firstName`, `lastName`, `fullName`, `username`, `email`, `phone`, `jobTitle`, `department`, `role`, `gender`, `birthday`, `street`, `address`, `city`, `region`, `country`, `countryCode`, `postcode`, `timezone`, `latitude`, `longitude`, `title`, `phrase`, `word`, `sentence`, `paragraph`, `html`, `slug`, `category`, `status`, `emoji`, `company`, `product`, `color`, `currency`, `language`, `languageCode`, `locale`, `sku`, `barcode`, `url`, `image`, `domain`, `ip`, `userAgent`, `path`, `fileName`, `mimeType`, `uuid`, `hex`, `base64`, `token`, `version`, `card`, `created`, `updated`, `past`, `future`, `start`, `end`, `date`, `dateTime`, `time`, `duration`, `integer`, `decimal`, `index`, `age`, `year`, `month`, `day`, `hour`, `count`, `bigCount`, `quantity`, `rating`, `share`, `percent`, `price`, `pixels`, `seconds`, `bytes`, `small`

</details>

### Types

| Entry | Meaning |
|---|---|
| `count` | How many objects exist |
| `key` | The field that identifies an object, if it is not `id` |
| `members` | The types to use for an interface or a union |
| `fields` | A value for each field |
| `records` | Objects with fixed values. Add the ID to change one object. |

### Server settings

| In `server:` | Environment variable | Meaning |
|---|---|---|
| `port` | `DARTPOLLO_MOCK_PORT` | Default `4000`, or the next free port when 4000 is taken |
| `path` | | Default `/graphql` |
| `lan` | `DARTPOLLO_MOCK_LAN` | `true` lets phones on the same network reach the server. Default `false`. |
| `origins` | `DARTPOLLO_MOCK_ORIGINS` | More websites that may call the GraphQL address. See [Web apps](#web-apps). |
| `allowedHosts` | `DARTPOLLO_MOCK_ALLOW_HOSTS` | More host names the server answers to. See [Host names](#host-names). |
| `stateFile` | `DARTPOLLO_MOCK_STATE_FILE` | Keeps changes over restarts |
| `logVariables` | | Shows variables in the request list |
| | `DARTPOLLO_MOCK_OPEN` | `false` does not open the browser, like `--no-open` |

`DARTPOLLO_MOCK_SCHEMA`, `DARTPOLLO_MOCK_SETTINGS` and `DARTPOLLO_MOCK_SEED` set the schema, the settings file and the seed. Lists are separated by commas. Options of the command come first, then environment variables, then the settings file.

<span class="filename">dartpollo_mock.yaml</span>

```yaml
schema: schema.graphql
server:
  port: 4100
  stateFile: mock-data.json
```

### Limits

Two limits catch mistakes, such as a huge file sent by accident. Change them under `limits:`.

| Entry | Default | Meaning |
|---|---|---|
| `requestBytes` | 100000000 | Size of a whole request, with or without files. A larger request gets the status 413 and a message that says how to raise the limit. |
| `listLength` | 1000 | The most items that one list returns, so that `first: 100000000` by mistake cannot hang the server |

<span class="filename">dartpollo_mock.yaml</span>

```yaml
limits:
  requestBytes: 500000000
  listLength: 5000
```

## Failures

A failure without `operation` and `field` affects every request. `field` is a name such as `Query.products` or `Product.price`.

```yaml
failures:
  - {name: Slow network, delay: 2s}
  - {operation: Products, error: Try again later, code: UNAVAILABLE}
  - {operation: Products, error: Some data is missing, partial: true}
  - {operation: Products, status: 503}
  - {operation: Products, timeout: 10s}
  - {field: Query.products, empty: true}
  - {field: Query.product, null: true}
  - {field: Product.reviews, error: Reviews are down, chance: 0.2}
```

| Entry | Meaning |
|---|---|
| `delay` | Wait before the answer. Can be combined with the others. |
| `error`, `code` | A GraphQL error. On a `field`, the other data is still returned. |
| `partial` | Return the data next to the error of an operation |
| `status` | An HTTP status |
| `timeout` | Wait, then close the connection without an answer |
| `empty` | Return empty lists |
| `null` | Return null. On a field that must not be null, this removes the object around it, as in a real API. |
| `chance` | The share of requests that fail, from 0 to 1. It follows the seed, so tests get the same result every time. |
| `enabled` | Whether it is on at the start. The control page can switch it. |

## Remembered changes

Mutations that create, update or delete an object change later results. The server works this out from the name, the arguments and the returned type, and prints what it found. It also prints the mutations it did not understand. Those return an answer but change nothing until you describe them:

```yaml
mutations:
  publishArticle: {action: update, type: Article, id: articleId, set: {status: PUBLISHED}}
  ping: {action: none}
```

`action` is `create`, `update`, `delete` or `none`. `id` is the argument with the ID, and `set` adds values that are not in the arguments. A mutation that changes several objects at once is not supported.

Changes stay in memory until the server stops. **Reset data** on the control page removes them. `remember: false` switches this off, and `stateFile` under `server` keeps the changes over restarts.

## File uploads

Mutations with the scalar `Upload` accept files in the [multipart request format](https://github.com/jaydenseric/graphql-multipart-request-spec), which `DioLink` and `HttpLink` use for a `MultipartFile`. `MockLink` accepts the same objects.

```graphql
scalar Upload

type Photo {
  id: ID!
  filename: String!
  mimeType: String!
  size: Int!
  url: String!
}

type Mutation {
  uploadPhoto(file: Upload!): Photo!
}
```

The result shows the name, type and size of the file in fields with names such as `filename`, `mimeType` and `size`. The content is dropped, so `url` stays made up. A new `Photo` is remembered like other changes. A request with files may be as large as `requestBytes`, which is 100 MB by default.

A test can check what was sent:

```dart
final file = mock.requests.last.variables!['file']! as MockFile;
expect(file.name, 'me.jpg');
```

<details>
<summary>Use <code>Upload</code> with generated types</summary>

Map the scalar to the class of your HTTP client. Replace `my_app` with your package name:

<span class="filename">build.yaml</span>

```yaml
scalar_mapping:
  - graphql_type: Upload
    dart_type:
      name: MultipartFile
      imports:
        - package:dio/dio.dart
    custom_parser_import: package:my_app/graphql/upload.dart
```

The link reads the file, so the functions return it as it is. Nullable files and lists need [functions of their own](../graphql-features/#custom-scalars-and-parsers):

<span class="filename">lib/graphql/upload.dart</span>

```dart
import 'package:dio/dio.dart';

MultipartFile fromDartMultipartFileToGraphQLUpload(MultipartFile file) => file;

// The generated code needs it, but a response has no files.
MultipartFile fromGraphQLUploadToDartMultipartFile(Object? _) =>
    throw UnsupportedError('A response has no files.');
```

</details>

## Control page

Open `http://127.0.0.1:4000/control/`. When the server starts in a terminal, it opens this page for you. There you can:

- add a schema, when the server has none yet;
- switch failures on and off, and add failures;
- view, edit and reset data;
- see the latest 200 requests.

Changes to failures last until the server stops or the settings reload.

The control page only opens on the computer that runs the server, also with `--lan`, because it can write files: the schema and the data file. Open it with `127.0.0.1` or `localhost`. It also opens with names under `localhost`, other loopback addresses and the names in [`allowedHosts`](#host-names), but never with the addresses of the emulators, the network address or the `.local` name of the computer, also not on the computer itself. Other websites cannot use it either.

The request list does not show header values or variables, because they can hold real tokens. `logVariables: true` under `server` shows variables.

### Control API

Everything the control page does, a script can do with the control API. It has the same rules as the page: only this computer can use it. Errors answer with a status that is not 2xx and `{"errors":[{"message":"..."}]}`.

`GET /control/api/state` describes the server. These entries are about the schema and the addresses:

| Entry | Meaning |
|---|---|
| `address` | The GraphQL address on this computer, such as `http://127.0.0.1:4000/graphql` |
| `networkAddresses` | GraphQL addresses for other devices. Empty without `--lan`. |
| `lan` | Whether other devices on the network can reach the server |
| `schema` | The schema files in use. Empty when there is none. |
| `needsSchema` | `true` when there is no schema yet |
| `canSave` | `true` when the server can save a schema and would use it |
| `whyCannotSave` | When `canSave` is `false`, why, with a next step, such as where the schema file must be. Otherwise `null`. |
| `schemaProblem` | The mistake in the schema or settings file, with a next step, or `null` |
| `folder` | The folder where a new schema is saved |

Save a schema. The server checks it and saves it in `folder`, as `schema.graphql` for SDL or `schema.json` for introspection JSON:

```bash
curl http://127.0.0.1:4000/control/api/schema \
  -H 'content-type: application/json' \
  -d '{"fileName": "my.graphql", "text": "type Query { hello: String }"}'
```

```json
{"saved":"/Users/me/shop/schema.graphql"}
```

Or ask a GraphQL server for its schema. The mock server sends an introspection query to the address and saves the answer as `schema.json`. `authorization` is optional:

```bash
curl http://127.0.0.1:4000/control/api/schema/fetch \
  -H 'content-type: application/json' \
  -d '{"address": "https://api.example.com/graphql", "authorization": "Bearer ..."}'
```

A schema with a mistake gets the status 400, with the mistake and a next step. When `canSave` is `false`, such as when a schema is already in use, the answer is 409 with the message of `whyCannotSave`, and the mock server does not ask the other server for anything. After a save, the server uses the new schema within about a second. A script can ask for `state` until `needsSchema` is `false`.

The other addresses under `/control/api/` are `requests`, `objects`, `object`, `object/restore`, `failures`, `failure` and `reset`.

## Web apps

Browsers tell the server which page sends a request. By default, only pages on your own computer may use the GraphQL address: `localhost`, `127.0.0.1` and `[::1]`, on any port, and the pages of the mock server itself. With `--lan`, pages on the network addresses of your computer may use it too, such as `http://192.168.1.20:3000`.

So other websites that you visit cannot use the server while it runs. Apps on phones and emulators, tests and command-line tools do not need this list, but they must use one of the [host names](#host-names) of the server.

A web app on another address must be listed under `server`. The list adds to the pages that are allowed by default:

<span class="filename">dartpollo_mock.yaml</span>

```yaml
server:
  origins: [http://shop.test:8080]
```

If the app calls the server by that name too, such as `http://shop.test:4000/graphql`, also add the name to `allowedHosts`: see [Host names](#host-names).

An entry with `http://` or `https://` allows only that scheme, and a port in it allows only that port. An entry without them, such as `shop.test`, allows both schemes on any port. `"*"` allows every website. Other websites get the status 403, before the server does any work for them.

### Host names

The server only answers to names that mean this computer, on any port:

- `localhost`, and names that end in `.localhost`, such as `shop.localhost`
- `127.0.0.1` and `[::1]`
- `10.0.2.2`, which the Android emulator uses, and `10.0.3.2`, which the Genymotion emulator uses
- with `--lan`, the network addresses of the computer, and the first part of its host name with `.local`, such as `my-mac.local`

Other names get the status 403, with a message that says which address to use. Without this check, a website could point one of its own names at your computer and use the server from your browser (DNS rebinding). That is why the list has no names that your computer asks the network about, such as its host name without `.local`, or `host.docker.internal`. The control page accepts fewer names: see [Control page](#control-page).

A changed network address works without a restart.

A name of your own gets 403 too, such as a name for your computer in `/etc/hosts`, or the name of the page that a development server passes on. Use `127.0.0.1` or `localhost` instead, let the development server change the name (such as with `changeOrigin: true` in Vite or webpack), or add the name:

```bash
dart run dartpollo_mock --allow-host shop.test --allow-host .dev.shop.test
```

<span class="filename">dartpollo_mock.yaml</span>

```yaml
server:
  allowedHosts: [shop.test, .dev.shop.test]
```

Only add names that this computer answers itself, such as names in `/etc/hosts`. The network's DNS answers other names, and whoever controls it can point them at your computer. Never add a public suffix such as `.co.uk` or `.github.io`, which would allow the names of other people. A name is matched without regard to case, on any port. A name with a leading dot, such as `.dev.shop.test`, also allows every name under it, such as `api.dev.shop.test`. `*`, empty names and a leading dot before a single part, such as `.test`, stop the server with a message. `MockServerSettings(allowedHosts: [...])` and `DARTPOLLO_MOCK_ALLOW_HOSTS`, with names separated by commas, do the same. The list applies to GraphQL and to the control page, and the control page still opens only on this computer. A web app on such a name, such as `http://shop.test:3000`, also needs the name in `origins`: see [Web apps](#web-apps).

Apps in Docker containers reach the server as `host.docker.internal`. Before you allow that name, make sure that this computer answers it itself:

- The name must be in the hosts file: `C:\Windows\System32\drivers\etc\hosts` on Windows, `/etc/hosts` on macOS and Linux.
- On Windows, Docker Desktop writes it there, with the computer's own address, when the setting "Add \*.docker.internal to host file" is on, under General. It is on by default.
- On macOS, Docker Desktop does not write it. Add a line such as `127.0.0.1 host.docker.internal` to `/etc/hosts`, and do the same on Linux when the name is not there.

Then start the server with `--allow-host host.docker.internal`. Without the hosts entry, the network's DNS answers the name, so a website could use it to reach GraphQL and the control page (DNS rebinding). Then only allow it on a network that you trust. The name also lets the containers use the control page, if Docker passes their connections on from `127.0.0.1`.

## Emulators and phones

| Device | Address |
|---|---|
| iOS simulator | `http://127.0.0.1:4000/graphql` |
| Android emulator | `http://10.0.2.2:4000/graphql` |
| Android phone with a cable | Run `adb reverse tcp:4000 tcp:4000`, then use `http://127.0.0.1:4000/graphql` |
| Phone on the same Wi-Fi | Start with `--lan`, then use the address that the server prints |

Apps on phones and emulators do not need `origins`, but a web app in the browser of a phone does: see [Web apps](#web-apps).

### Phones on the same Wi-Fi

By default only your own computer can reach the server. `--lan` lets every device on the same network reach it:

```bash
dart run dartpollo_mock --lan
```

The server prints the address to use on the phone, such as `http://192.168.1.20:4000/graphql`, and this warning: "Anyone on this network can reach it. Never put it on the internet."

> **Only on a network you trust.** With `--lan`, anyone on the same network can query the fake data and change it with mutations. Use it at home or in the office, not on public Wi-Fi.

The control page still opens only on your computer. An iPhone asks once whether the app may use the local network.

`server: {lan: true}` in the settings, `DARTPOLLO_MOCK_LAN=true` and `MockServerSettings(lan: true)` in Dart do the same.

## Not supported

Subscriptions return an error that says so. Several operations in one request, `@defer` and `@stream` are not supported either. The [package README](https://github.com/dwikyhardi/dartpollo/tree/main/packages/dartpollo_mock#differences-from-graphql-js) lists the known differences from `graphql-js`.
