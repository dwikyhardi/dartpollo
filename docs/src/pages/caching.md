---
layout: ../layouts/DocsLayout.astro
title: Caching
description: Understand DartpolloCachedClient policies, TTL, stores, invalidation, and limitations.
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

The default store is an unbounded in-memory store. The default policy is `cacheFirst`; a null default TTL means entries do not expire.

## Policy behavior

| Policy | Cache hit | Cache miss | Network data |
|---|---|---|---|
| `cacheFirst` | Return cache | Request network | Write to cache |
| `networkFirst` | Used only after a thrown network/link failure, but not after a cancellation | Rethrow network failure | Write to cache |
| `cacheOnly` | Return cache | Empty stream | No request |
| `networkOnly` | Ignore cache read | Request network | **Still writes** to cache |
| `cacheAndNetwork` | Emit cache, then request network | Request network | Emit and cache network data |

> `execute(...cacheOnly...)` throws `StateError` on a cache miss because it awaits the first event of an empty stream. Use `stream` when an empty result is a valid outcome.

A request whose variables are not JSON, such as a file upload, is never cached. It goes to the network with every policy except `cacheOnly`, where it is a cache miss.

A mutation is never cached. It goes to the network with every policy except `cacheOnly`, which does not send it: `stream` is empty and `execute` throws.

A subscription is never cached. It always goes to the next link, with every policy, also `cacheOnly`.

A response with GraphQL errors is returned but not stored, and an entry that is already there stays.

Use `stream`, not `execute`, for `cacheAndNetwork`; `execute` returns only the first emission.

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

Shortcuts include `withoutCache()`, `cacheOnly()`, and `cacheAndNetwork()`.

Current limitation: `withCacheTtl(null)` leaves the context unchanged, so it cannot override a non-null client default to “never expire.”

## Mutations and invalidation

Mutations need no policy of their own. Query entries are not updated automatically, so evict the affected queries after a mutation.

<span class="filename">lib/update_viewer.dart</span>

```dart
await client.execute(UpdateViewerMutation(variables: input));

await client.evictCache(ViewerQuery());
```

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

`writeCache` accepts a raw GraphQL data map. Its null TTL means that manually written entry does not expire; it does not inherit the client default.

`writeCache`, `evictCache` and `clearCache` complete when the store has finished the change, and throw when it failed. After an awaited `clearCache`, a Hive store is empty in memory and on disk. A request that was still running can store its response after that, so stop the requests of the old user before you clear the cache at logout.

## Stores

### In memory

`InMemoryCacheStore(maxSize: n)` uses entry-count LRU eviction. Reads refresh recency. Omit `maxSize` for an unbounded ephemeral store.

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

The client does not close its store. Hive removes expired or corrupt entries lazily and offers `compact`, `getStats`, and `isOpen`.

### Custom store

Extend `CacheStore` and implement `get`, `set`, `delete`, `clear`, and `getAll`. A class that implements `CacheStore` instead also needs `size`, `contains`, and `evictExpired`. Implementations should filter and remove expired `CacheEntry` values.

`get` and `getAll` are synchronous. `set`, `delete`, and `clear` return `void`, or a future when the change is finished later. The cache methods of the client await that future. A read right after the call must already see the change.

## Cache isolation

The key hashes operation name, printed document, and JSON variables. It does **not** include endpoint, headers, authenticated user, or arbitrary request context. Do not share one store namespace across users or endpoints; clear or isolate stores when identity changes.
