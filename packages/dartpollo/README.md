# dartpollo

[Documentation](https://dwikyhardi.github.io/dartpollo/) · [Getting started](https://dwikyhardi.github.io/dartpollo/getting-started/)

This package is a Dart GraphQL client with an optional cache. It runs the typed queries that [dartpollo_generator](https://pub.dev/packages/dartpollo_generator) generates.

## Features

- Execute generated query classes and get typed responses.
- Stream responses. With `cacheAndNetwork`, the stream gives the cached data first, if there is any, and then the data from the network.
- Cache responses in memory, in Hive or in your own `CacheStore`.
- Choose a cache policy for each request: `cacheFirst`, `networkFirst`, `cacheOnly`, `networkOnly` or `cacheAndNetwork`.
- Set a time to live (TTL) for all cache entries or for one request.
- Read, write, evict and clear cache entries from your code.
- Cancel a running request with Dio's `CancelToken`.
- Catch the typed DioLink exceptions, which this package re-exports.
- Send requests with Dio, or pass your own `gql_link` chain.

## Installation

These instructions are for the published version `0.3.0-alpha.2`, which needs Dart `^3.12.0`. The [complete runtime guide](https://dwikyhardi.github.io/dartpollo/dartpollo-client/) shows the setup and a program that you can run. The snippets below are excerpts that use your own queries and values.

```yaml
dependencies:
  dartpollo: 0.3.0-alpha.2
  equatable: ^3.0.0
  gql: ^1.0.1
  json_annotation: ^4.12.0

dev_dependencies:
  build_runner: ^2.10.0
  dartpollo_generator: 0.3.0-alpha.2
  json_serializable: ^6.11.0
```

## Usage

### Basic client

```dart
import 'package:dartpollo/dartpollo.dart';

final client = DartpolloClient('https://api.example.com/graphql');
final response = await client.execute(MyQuery());
print(response.data);

// Don't forget to dispose when done
client.dispose();
```

### Default headers

```dart
final client = DartpolloClient(
  'https://api.example.com/graphql',
  defaultHeaders: {'Authorization': 'Bearer token'},
);
```

### Custom Dio instance

```dart
import 'package:dio/dio.dart';

final dio = Dio()
  ..options.headers['Authorization'] = 'Bearer token';

final client = DartpolloClient(
  'https://api.example.com/graphql',
  client: dio,
);
```

### GET requests for queries

```dart
// Useful for CDN caching
final client = DartpolloClient(
  'https://api.example.com/graphql',
  useGETForQueries: true,
);
```

### Request cancellation

```dart
final cancelToken = CancelToken();
final response = await client.execute(
  MyQuery(),
  context: Context().withCancelToken(cancelToken),
);

// Cancel the request (e.g., on widget dispose)
cancelToken.cancel('Widget disposed');
```

### Error handling

```dart
try {
  final response = await client.execute(MyQuery());
} on DioLinkServerException catch (e) {
  print('Server error: ${e.response.statusCode}');
} on DioLinkTimeoutException {
  print('Request timed out');
} on DioLinkCanceledException {
  print('Request was cancelled');
} on DioLinkParserException {
  print('Failed to parse response');
}
```

### From custom link

```dart
final client = DartpolloClient.fromLink(
  Link.from([
    DedupeLink(),
    DioLink('https://api.example.com/graphql'),
  ]),
);
```

### Cached client

```dart
final client = DartpolloCachedClient(
  'https://api.example.com/graphql',
  cacheStore: InMemoryCacheStore(maxSize: 100),
  defaultCachePolicy: CachePolicy.cacheFirst,
  defaultCacheTtl: Duration(minutes: 5),
);

// Execute with default cache policy
final response = await client.execute(MyQuery());

// Override cache policy per-request
final freshResponse = await client.execute(
  MyQuery(),
  context: Context().withCachePolicy(CachePolicy.networkOnly),
);

// Override both policy and TTL
final customResponse = await client.execute(
  MyQuery(),
  context: Context().withCache(
    policy: CachePolicy.cacheFirst,
    ttl: Duration(hours: 1),
  ),
);
```

### Streaming responses

```dart
// Useful with cacheAndNetwork to get cached data first, then fresh data
client.stream(
  MyQuery(),
  context: Context().cacheAndNetwork(),
).listen((response) {
  // First emission: cached data (if available)
  // Second emission: fresh network data
  print(response.data);
});
```

### Direct cache management

```dart
// Read from cache
final cached = await client.readCache(MyQuery());

// Write to cache (e.g., optimistic updates)
await client.writeCache(
  MyQuery(),
  {'user': {'id': '123', 'name': 'John Doe'}},
  ttl: Duration(minutes: 10),
);

// Evict a specific query from cache
await client.evictCache(MyQuery());

// Evict every entry of that operation, for all variables
await client.evictOperation('MyQuery');

// Clear all cache
await client.clearCache();

// Get cache statistics
final stats = client.getCacheStats();
print('Cache size: ${stats['size']}');
```

## API

### Clients

- `DartpolloClient(String graphQLEndpoint, {Dio? client, Map<String, String> defaultHeaders, bool useGETForQueries, bool serializableErrors})` creates a client that sends requests with Dio.
- `DartpolloClient.fromLink(Link link)` creates a client from your own link chain.
- `DartpolloCachedClient(String graphQLEndpoint, {Dio? client, CacheStore? cacheStore, CachePolicy defaultCachePolicy, Duration? defaultCacheTtl, Map<String, String> defaultHeaders, bool useGETForQueries, bool serializableErrors})` creates a client that sends requests with Dio and caches the responses.
- `DartpolloCachedClient.fromLink(Link link, {required CacheLink cacheLink, DioLink? dioLink})` creates a cached client from your own link chain.

### Client methods

| Method | Available on | Description |
|--------|-------------|-------------|
| `execute(query, {context})` | Both | Execute a query and return a typed response |
| `stream(query, {context})` | Both | Stream typed responses (useful with `cacheAndNetwork`) |
| `readCache(query)` | `DartpolloCachedClient` | Read cached data for a query |
| `writeCache(query, data, {ttl})` | `DartpolloCachedClient` | Write data to cache |
| `evictCache(query)` | `DartpolloCachedClient` | Remove a query from cache |
| `evictOperation(operationName)` | `DartpolloCachedClient` | Remove every entry of one operation |
| `clearCache()` | `DartpolloCachedClient` | Clear all cached data |
| `getCacheStats()` | `DartpolloCachedClient` | Get cache size and configuration info |
| `dispose()` | Both | Close the Dio client, also one that you passed in |

### Cache

- `CacheStore` is the interface that every cache store implements.
- `InMemoryCacheStore` keeps entries in memory, with an optional maximum size.
- `HiveCacheStore` keeps entries with Hive, so they survive a restart.
- `CacheLink` is the GQL link that reads responses from the cache and stores them there.
- `CachePolicy` is the enum of cache policies: `cacheFirst`, `networkFirst`, `cacheOnly`, `networkOnly` and `cacheAndNetwork`.
- `CacheEntry` holds the data, the timestamp and the TTL of one entry.
- `CacheContextExtension` adds methods to `Context` that set the cache options of one request.
- `CachePolicyEntry` and `CacheTtlEntry` are the context entries that those methods add.

### Context extensions

`CacheContextExtension` adds these methods to `Context`. Each one applies to one request:

| Method | Description |
|--------|-------------|
| `withCachePolicy(CachePolicy)` | Override cache policy |
| `withCacheTtl(Duration?)` | Override cache TTL |
| `withCache({policy, ttl})` | Override both policy and TTL |
| `withoutCache()` | Shorthand for `networkOnly` |
| `cacheOnly()` | Shorthand for `cacheOnly` |
| `cacheAndNetwork()` | Shorthand for `cacheAndNetwork` |
| `withCancelToken(CancelToken)` | Attach a Dio `CancelToken` to cancel the request |

### DioLink exceptions

This package re-exports these exceptions from `gql_dio_link`:

| Exception | When |
|-----------|------|
| `DioLinkServerException` | HTTP status 300 or higher, or a response with neither data nor errors |
| `DioLinkTimeoutException` | Timeout while connecting, sending or receiving |
| `DioLinkCanceledException` | Request cancelled via `CancelToken` |
| `DioLinkParserException` | Response parsing failed |
| `DioLinkUnkownException` | Any other Dio error |

## Migration guide

Follow these steps if your version of `dartpollo` still contains the code generator.

### 1. Update `pubspec.yaml`

The code generator is now a separate package. Add `dartpollo_generator` as a dev dependency.

**Before:**
```yaml
dependencies:
  dartpollo:
    # your version/path

dev_dependencies:
  build_runner: ^2.10.0
```

**After:**
```yaml
dependencies:
  dartpollo: 0.3.0-alpha.2
  equatable: ^3.0.0
  gql: ^1.0.1
  json_annotation: ^4.12.0

dev_dependencies:
  build_runner: ^2.10.0
  dartpollo_generator: 0.3.0-alpha.2
  json_serializable: ^6.11.0
```

You do not need to add `dartpollo_annotation`, because `dartpollo` depends on it.

### 2. Update `build.yaml`

Make two changes:

1. Change the builder key from `dartpollo:` to `dartpollo_generator|dartpollo:`. The new key has the format `package|builder_name`.
2. Remove every `output:` entry from `schema_mapping`. The generator now writes its files to `__generated__/` directories.

**Before:**
```yaml
targets:
  $default:
    sources:
      - $package$
      - lib/**
      - schema.graphql
    builders:
      dartpollo:
        options:
          schema_mapping:
            - schema: schema.graphql
              queries_glob: lib/graphql/viewer.graphql
              output: lib/__generated__
```

**After:**
```yaml
targets:
  $default:
    sources:
      - $package$
      - lib/**
      - schema.graphql
    builders:
      dartpollo_generator|dartpollo:  # Updated builder key
        options:
          generate_helpers: true
          schema_mapping:
            - schema: schema.graphql
              queries_glob: lib/graphql/viewer.graphql
              # The output option is gone. Files go to __generated__/
```

The [dartpollo_generator README](https://pub.dev/packages/dartpollo_generator) lists all options.

### 3. Regenerate code

```bash
dart run build_runner clean
dart run build_runner build --delete-conflicting-outputs
```

### 4. No import changes needed

Keep your imports of `package:dartpollo/dartpollo.dart`. That file re-exports all types from `dartpollo_annotation`, so your code and the generated code find them there.

## Related packages

- [dartpollo_generator](https://pub.dev/packages/dartpollo_generator) generates the Dart code from a GraphQL schema and operations.
- [dartpollo_annotation](https://pub.dev/packages/dartpollo_annotation) contains the types that the client and the generator share.
