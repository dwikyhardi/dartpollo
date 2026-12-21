---
layout: ../layouts/DocsLayout.astro
title: Mock server
description: Turn a GraphQL schema into a working fake API for apps and tests.
---

<header class="page-lead">

# Mock server

Turn a GraphQL schema into a working fake API, for building an app before its backend exists and for testing loading, empty and error states.

</header>

## Quick start

Add the package to a Dart or Flutter project:

<span class="filename">pubspec.yaml</span>

```yaml
dev_dependencies:
  dartpollo_mock: ^0.1.0-alpha.1
```

Save a schema. An SDL file or an introspection JSON file both work:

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

Start the server:

```bash
dart pub get
dart run dartpollo_mock schema.graphql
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

All settings below also exist in Dart, with the same names: `MockApi(schema, settings: MockSettings(...))`. `MockSettings.fromYaml` reads the text of a settings file. `MockValue.custom` gives a value with your own Dart function.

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

The command reads `dartpollo_mock.yaml` from the current folder, or the file after `--settings`. Every entry is optional. A wrong name or value gives a message with the line and, if possible, the right name.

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

Changes stay in memory until the server stops. **Reset data** on the control page removes them. `remember: false` switches this off, and `stateFile` keeps the changes over restarts.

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

The result shows the name, type and size of the file in fields with names such as `filename`, `mimeType` and `size`. The content is dropped, so `url` stays made up. A new `Photo` is remembered like other changes.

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

Open `http://127.0.0.1:4000/control/` to switch failures on and off, add failures, view, edit and reset data, and see recent requests. Changes to failures last until the server stops or the settings reload. Other websites cannot use this page.

The request list does not show header values or variables, because they can hold real tokens. `logVariables: true` under `server` shows variables.

## Web apps

Browsers tell the server which page sends a request. By default, only pages on your own computer may use the GraphQL address: `localhost`, `127.0.0.1` and `[::1]`, on any port, and the pages of the mock server itself. Other websites that you visit cannot use the server while it runs. Apps on phones and emulators, tests and command-line tools are not affected.

A web app on another address must be listed under `server`. The list replaces the default, so keep the addresses of your computer if you still need them:

<span class="filename">dartpollo_mock.yaml</span>

```yaml
server:
  origins: [localhost, 127.0.0.1, "[::1]", https://app.example.com]
```

An entry with `http://` or `https://` allows only that scheme, and a port in it allows only that port. An entry without them, such as `localhost`, allows both schemes on any port. `"*"` allows every website. Other websites get the status 403, before the server does any work for them.

A phone or another computer that opens your web app from your computer, such as `http://192.168.1.20:3000`, sends the network address of your computer. Add that address, and let others reach the server:

```bash
DARTPOLLO_MOCK_TOKEN="choose a long password" \
DARTPOLLO_MOCK_ORIGINS="localhost,127.0.0.1,[::1],192.168.1.20" \
dart run dartpollo_mock --host 0.0.0.0
```

## Emulators and phones

| Device | Address |
|---|---|
| iPhone simulator | `http://127.0.0.1:4000/graphql` |
| Android emulator | `http://10.0.2.2:4000/graphql` |
| Android phone with a cable | Run `adb reverse tcp:4000 tcp:4000`, then use `http://127.0.0.1:4000/graphql` |
| Phone on the same Wi-Fi | `http://<address of your computer>:4000/graphql` |

By default only your own computer can reach the server. For a phone on the same Wi-Fi, let others reach it and choose a password for the control page:

```bash
DARTPOLLO_MOCK_TOKEN="choose a long password" dart run dartpollo_mock --host 0.0.0.0
```

The GraphQL address does not ask for the password, so anyone in your network can query the fake data. An iPhone asks once whether the app may use the local network. Apps on phones and emulators do not need `origins`, but a web app in the browser of a phone does: see [Web apps](#web-apps).

## Self-hosting

The server does not start without a password of at least 8 characters when others can reach it. There is no default password.

### Docker

The [package folder](https://github.com/dwikyhardi/dartpollo/tree/main/packages/dartpollo_mock) has a `Dockerfile` and a `compose.yaml` for amd64 and arm64. The container does not run as root and has a health check. Put `schema.graphql` and, if you have one, `dartpollo_mock.yaml` into a folder named `mock` next to `compose.yaml`:

```bash
DARTPOLLO_MOCK_TOKEN="choose a long password" docker compose up --build
```

Only the computer that runs Docker can reach port 4000. Put a reverse proxy in front of it to share it.

### Without Docker

Compile the command in a copy of the repository. The result is one file that does not need Dart:

```bash
dart pub get
dart compile exe packages/dartpollo_mock/bin/dartpollo_mock.dart -o dartpollo_mock
```

On Linux, systemd can keep it running:

<span class="filename">/etc/systemd/system/dartpollo-mock.service</span>

```ini
[Service]
ExecStart=/opt/mock/dartpollo_mock
WorkingDirectory=/opt/mock
Environment=DARTPOLLO_MOCK_TOKEN_FILE=%d/token
LoadCredential=token:/etc/dartpollo-mock-token
DynamicUser=yes
Restart=on-failure

[Install]
WantedBy=multi-user.target
```

### HTTPS with a reverse proxy

Keep the server on `127.0.0.1` and let the proxy add HTTPS. Tell the server its public name, and that the proxy passes on the address of visitors:

<span class="filename">dartpollo_mock.yaml</span>

```yaml
schema: schema.graphql
server:
  hosts: [mock.example.com]
  trustProxy: true
```

Caddy gets a certificate by itself:

<span class="filename">Caddyfile</span>

```text
mock.example.com {
  reverse_proxy 127.0.0.1:4000
}
```

With nginx, pass on the name and the address:

<span class="filename">nginx.conf</span>

```nginx
location / {
  proxy_pass http://127.0.0.1:4000;
  proxy_set_header Host $http_host;
  proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
  client_max_body_size 10m; # For file uploads. The default is 1m.
}
```

Only set `trustProxy` behind your own proxy. Otherwise visitors can choose the address that the rate limit sees.

### Public demo

`demo: true` under `server`, or `--demo`, lets visitors look at the control page without a password, but not change its settings. Each visitor gets a separate copy of the data for their mutations. `visitorChanges: false` switches mutations off. Visitors are told apart by address, so people behind one network share a copy.

### Server settings

| In `server:` | Environment variable | Meaning |
|---|---|---|
| `host` | `DARTPOLLO_MOCK_HOST` | The address to listen on. Default `127.0.0.1`. |
| `port` | `DARTPOLLO_MOCK_PORT` | Default `4000` |
| `path` | | Default `/graphql` |
| `origins` | `DARTPOLLO_MOCK_ORIGINS` | Websites that may call the GraphQL address. Default: pages on your computer. See [Web apps](#web-apps). |
| `hosts` | `DARTPOLLO_MOCK_HOSTS` | Public names of the server |
| `tokenFile` | `DARTPOLLO_MOCK_TOKEN_FILE` | A file with the password |
| | `DARTPOLLO_MOCK_TOKEN` | The password |
| `stateFile` | `DARTPOLLO_MOCK_STATE_FILE` | Keeps changes over restarts |
| `demo` | `DARTPOLLO_MOCK_DEMO` | Read-only control page |
| `visitorChanges` | | Whether visitors of a demo can use mutations. Default `true`. |
| `trustProxy` | `DARTPOLLO_MOCK_TRUST_PROXY` | Reads the visitor address from the proxy |
| `logVariables` | | Shows variables in the request list |

`DARTPOLLO_MOCK_SCHEMA`, `DARTPOLLO_MOCK_SETTINGS` and `DARTPOLLO_MOCK_SEED` set the schema, the settings file and the seed. Lists are separated by commas. Options of the command come first, then environment variables, then the settings file.

### Limits

These protect a shared server. Change them under `limits:`.

| Entry | Default | Meaning |
|---|---|---|
| `bodyBytes` | 256000 | Size of a request, without files |
| `uploadBytes` | 10000000 | Size of a request with files |
| `depth` | 20 | Levels of fields in an operation |
| `fields` | 50000 | Fields in one response, and other work for it |
| `responseBytes` | 10000000 | Size of one response, counting every byte |
| `listLength` | 1000 | Items in one list |
| `storedObjects` | 5000 | Objects with remembered changes |
| `storedBytes` | 5000000 | Size of the remembered changes |
| `requestsPerMinute` | 600 | Requests from one address. Off when only your computer can reach the server. |
| `openRequests` | 200 | Requests at the same time |

Some limits are fixed:

- A request must arrive within 15 seconds, or within 2 minutes when it has files. Otherwise the answer is 408.
- A client must read its answer within 30 seconds. Answers that wait for their clients may use 50 MB together, or `responseBytes` if that is more. Past that, large answers get 503.
- An address longer than `bodyBytes` gets 414. Send long operations with POST.
- An operation may nest at most 200 levels deep, counting the fragments it uses.
- Like `graphql-js`, the server stops after 50 errors in variables and after 100 errors in an operation.

## Not supported

Subscriptions return an error that says so. Several operations in one request, `@defer` and `@stream` are not supported either. The [package README](https://github.com/dwikyhardi/dartpollo/tree/main/packages/dartpollo_mock#differences-from-graphql-js) lists the known differences from `graphql-js`.
