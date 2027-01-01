---
layout: ../layouts/DocsLayout.astro
title: Caching
description: Policies, TTL, stores and invalidation of DartpolloCachedClient, and what it does not cache.
---

<header class="page-lead">

# Caching

`DartpolloCachedClient` stores complete operation responses. Your application controls expiry and invalidation.

</header>

## Create a cached client

<span class="filename">lib/graphql_client.dart</span>

```dart
final client = DartpolloCachedClient(
  endpoint,
  cacheStore: InMemoryCacheStore(maxSize: 100),
  defaultCachePolicy: CachePolicy.cacheFirst,
  defaultCacheTtl: Duration(minutes: 5),
);
```

The default store keeps entries in memory, without a size limit. The default policy is `cacheFirst`. Without a `defaultCacheTtl`, entries do not expire.

## Policy behavior

| Policy | Cache hit | Cache miss | Network data |
|---|---|---|---|
| `cacheFirst` | Return cache | Request network | Write to cache |
| `networkFirst` | Used only after a thrown network or link failure, not after a cancellation or HTTP status 401 | Rethrow network failure | Write to cache |
| `cacheOnly` | Return cache | Empty stream | No request |
| `networkOnly` | Ignore cache read | Request network | **Still writes** to cache |
| `cacheAndNetwork` | Emit cache, then request network | Request network | Emit and cache network data |

> `execute(...cacheOnly...)` throws `StateError` on a cache miss because it awaits the first event of an empty stream. Use `stream` when an empty result is a valid outcome.

A request whose variables are not JSON, such as a file upload, is never cached. It goes to the network with every policy except `cacheOnly`, where it is a cache miss.

A mutation is never cached. It goes to the network with every policy except `cacheOnly`, which does not send it: `stream` is empty and `execute` throws.

A subscription is never cached. It always goes to the next link, with every policy, also `cacheOnly`.

A response with GraphQL errors is returned but not stored, and an entry that is already there stays.

With `networkFirst`, a response with the HTTP status 401 throws, because the server refused the user. The entry stays in the cache. Call `clearCache()` when the user must not see the old data again.

Use `stream`, not `execute`, for `cacheAndNetwork`, because `execute` returns only the first response.

## Per-request policy and TTL

<span class="filename">lib/viewer_request.dart</span>

```dart
final response = await client.execute(
  ViewerQuery(),
  context: const Context().withCache(
    policy: CachePolicy.networkFirst,
    ttl: Duration(minutes: 10),
  ),
);
```

`withoutCache()`, `cacheOnly()` and `cacheAndNetwork()` are shortcuts for a policy. `withoutCache()` means `networkOnly`.

`withCacheTtl(null)` leaves the context unchanged. When the client has a default TTL, it does not turn expiry off for the request.

## Mutations and invalidation

Mutations need no policy of their own. A mutation does not update stored queries, so evict the affected ones after it.

<span class="filename">lib/update_viewer.dart</span>

```dart
await client.execute(UpdateViewerMutation(variables: input));

await client.evictCache(ViewerQuery());
```

`evictCache` removes only the entry with exactly the variables of that query. To remove every entry of an operation, such as all pages of a list, pass its name.

<span class="filename">lib/update_viewer.dart</span>

```dart
await client.evictOperation('Viewer');
```

The name is the one in the GraphQL document, not the name of the Dart class. A request that was still running can store its response after the eviction.

## Direct cache access

<span class="filename">lib/cache_maintenance.dart</span>

```dart
final cached = await client.readCache(ViewerQuery());

await client.writeCache(
  ViewerQuery(),
  {'viewer': {'login': 'octocat'}},
  ttl: Duration(minutes: 10),
);

await client.evictCache(ViewerQuery());
await client.clearCache();
final stats = client.getCacheStats();
```

`writeCache` accepts a raw GraphQL data map. Without a `ttl`, the entry does not expire, even when the client has a default TTL.

`writeCache`, `evictCache`, `evictOperation` and `clearCache` complete when the store has finished the change, and throw when it failed. After an awaited `clearCache`, a Hive store is empty in memory and on disk. A request that was still running can store its response after that, so stop the requests of the old user before you clear the cache at logout.

The cache keeps its own copy of the data. You can change a response or the data that you read or wrote, and the stored entry stays the same. To change the entry, write it back.

## Stores

### In memory

`InMemoryCacheStore(maxSize: n)` keeps at most `n` entries. When it is full, it removes the entry that was not used for the longest time. Reading an entry counts as use. Without `maxSize`, the store has no size limit.

### Hive

<span class="filename">lib/graphql_cache.dart</span>

```dart
Hive.init(appDataPath);
final store = await HiveCacheStore.open('graphql_cache');
final client = DartpolloCachedClient(endpoint, cacheStore: store);

// Shutdown
client.dispose();
await store.close();
```

The client does not close its store. `HiveCacheStore` removes an expired or damaged entry when it reads it. It also has `compact`, `getStats` and `isOpen`.

### Custom store

Extend `CacheStore` and implement `get`, `set`, `delete`, `clear`, and `getAll`. A class that implements `CacheStore` instead also needs `size`. Your store should leave out and remove expired `CacheEntry` values.

`get` and `getAll` are synchronous. `set`, `delete`, and `clear` return `void`, or a future when the change is finished later. The cache methods of the client await that future. A read right after the call must already see the change.

## Cache isolation

The cache key is the operation name and a hash of the name, the printed document and the JSON variables. The order of the keys in the variables does not matter. The order of a list does. It does **not** include the endpoint, the headers, the signed-in user or other request context. Do not share one store namespace between users or endpoints. When the user changes, clear the store or use a separate one.
