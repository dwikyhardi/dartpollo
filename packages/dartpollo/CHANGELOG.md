## 0.3.0-alpha.2

- With `networkFirst`, a response with the HTTP status 401 throws instead of returning old data from the cache. The entry stays in the cache. Catch `DioLinkServerException` and read `error.response.statusCode`. Other failures still use the cache

## 0.3.0-alpha.1

- **Breaking:** the package needs Dart `^3.12.0`, like the generator
- **Breaking:** the cache key is now `<operationName>:<hash>`. Entries stored by older versions are no longer found
- `DartpolloCachedClient.evictOperation` and `CacheLink.evictOperation` remove every entry of one operation
- The order of the keys in variables no longer changes the cache key
- Changing response data, read data or written data no longer changes the cached entry. `CacheEntry` now keeps a copy of its data
- The package can be installed together with `graphql` 5.2.x. It now accepts `gql_dedupe_link` 2.x as well as 4.x
- The package needs `hive_ce` 2.26.4 or newer. With older versions, data written while `clearCache` was still running could be lost

## 0.2.0

- **Breaking:** `CacheStore` no longer has `contains` and `evictExpired`. Use `get(key) != null` and `getAll()`: the stores of this package remove expired entries when they are read. A store of your own keeps its methods, but must drop their `@override`
- **Breaking:** `CacheEntry` no longer has `copyWith`. Call the constructor

## 0.1.0-alpha.8

- The cache key now contains the query text. After you changed the fields of a query, the cache could still answer with the data of the old query. Entries stored by older versions are no longer found
- `DartpolloCachedClient` can send file uploads. A request whose variables are not JSON goes to the network without the cache, with every policy except `cacheOnly`
- A response with GraphQL errors is no longer stored in the cache, where it later looked like a success or replaced a good entry
- A subscription is no longer answered from the cache or stored in it. With the default policy, the second use of a subscription gave one old event and ended
- A mutation is no longer answered from the cache or stored in it, whatever the policy. With the default policy, sending the same mutation twice did not reach the server the second time. With `networkFirst`, a mutation that failed could look like a success. With `cacheOnly`, a mutation is not sent and `execute` throws, as for a query that is not in the cache
- With `networkFirst`, a cancelled request throws `DioLinkCanceledException` instead of returning old data from the cache
- `HiveCacheStore` treats a damaged entry as a miss and removes it. Before, one such entry made `get`, `size`, `getAll` and `evictExpired` throw every time
- Two `CacheEntry` objects are equal when their data is equal. Before, the printed text was compared, so different data could be equal and the order of the keys mattered
- The text of an `InMemoryCacheStore` without a size limit no longer says `unlimited%`
- `clearCache`, `evictCache` and `writeCache` wait until `HiveCacheStore` has changed the file. Before, `readCache` could return the data of a logged-out user after an awaited `clearCache`, and a failed write could not be caught
- A query still gives its answer when the store cannot keep it. An error that `set` of a `CacheStore` threw ended the query
- `set`, `delete` and `clear` of a `CacheStore` may return a future, which the client awaits. Stores that return `void` need no change. With the lint `unawaited_futures`, the analyzer now marks direct calls that are not awaited

## 0.1.0-alpha.7

- Link the documentation website from package metadata and the README
- Clarify installation and usage instructions (no package API changes)
- Bumped `dartpollo_annotation` to `^0.1.0-alpha.7`

## 0.1.0-alpha.6

- Version bump to keep the monorepo packages aligned (no functional changes)

## 0.1.0-alpha.4

- Raised minimum Dart SDK constraint to `^3.10.0`
- Bumped `crypto` to `^3.0.7`
- Bumped `json_annotation` to `^4.12.0`
- Bumped dev dependency `pedantic_mono` to `^1.35.0`

## 0.1.0-alpha.3

- Dropped unused workspace dependencies from `pubspec.yaml`
- Bumped `dartpollo_annotation` constraint to `^0.1.0-alpha.3`
- Updated example projects (GitHub, Pokémon) to consume the latest generator output (Freezed-style headers, `// dart format off`)

## 0.1.0-alpha.2

- Migrated HTTP layer from `gql_http_link` / `http` to `gql_dio_link` / `dio` for both `DartpolloClient` and `DartpolloCachedClient`
- Added support for custom `Dio` instance via `client` parameter (replaces `httpClient`)
- Added `defaultHeaders` parameter to both clients for convenient header configuration
- Added `useGETForQueries` parameter to send queries as GET requests (useful for CDN caching)
- Added `serializableErrors` parameter for Flutter isolate compatibility
- Added `withCancelToken(CancelToken)` context extension for request cancellation
- Re-exported DioLink exception types (`DioLinkServerException`, `DioLinkTimeoutException`, `DioLinkCanceledException`, `DioLinkParserException`, `DioLinkUnkownException`) for typed error handling
- Re-exported `Dio` and `CancelToken` from `dartpollo.dart` barrel file
- Fixed `dispose()` to use `DioLink.close()` instead of `DioLink.client.close()` for proper cleanup
- Updated `DartpolloCachedClient.fromLink` to accept `DioLink` instead of `HttpLink`
- Updated example projects (GitHub, Pokémon) to use Dio-based client
- Improved DartDoc documentation across all public APIs
- Updated README with comprehensive usage examples and API reference

## 0.1.0-alpha.1

### Breaking Changes

- Package decoupled into monorepo: `dartpollo` (client), `dartpollo_generator` (code gen), `dartpollo_annotation` (shared types)
- Code generator moved to separate `dartpollo_generator` package — add it as a dev dependency
- `build.yaml` builder key changed from `dartpollo:` to `dartpollo_generator|dartpollo:`
- Shared types (`GraphQLQuery`, `GraphQLResponse`, etc.) moved to `dartpollo_annotation` (re-exported from `dartpollo` barrel — no import changes needed)

## 0.0.2

- Added general build options
- Fix some lint errors

## 0.0.1

- Initial release
- Generate Dart types from GraphQL schemas and queries
- Support for fragments, mutations, subscriptions
- Custom scalar mapping
- json_serializable integration
