// `FutureOr<void>` lets a subclass return either void or a future.
// ignore_for_file: avoid_futureor_void

import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:developer';

import 'package:crypto/crypto.dart';
import 'package:gql/ast.dart';
import 'package:gql/language.dart';
import 'package:gql_dio_link/gql_dio_link.dart';
import 'package:gql_exec/gql_exec.dart';
import 'package:gql_link/gql_link.dart';

import 'cache_context.dart';
import 'cache_entry.dart';
import 'cache_policy.dart';
import 'cache_store.dart';
import 'in_memory_cache_store.dart';

/// A [Link] that provides caching capabilities for GraphQL requests.
///
/// CacheLink intercepts GraphQL requests and responses, storing them according
/// to the configured [CachePolicy]. It integrates seamlessly into the gql_link
/// chain and can be combined with other links like DedupeLink and DioLink.
///
/// A subscription always goes to the next link and is never stored, whatever
/// the policy. A mutation goes there too and is never stored, but
/// [CachePolicy.cacheOnly] does not send it and gives no response.
///
/// Example:
/// ```dart
/// final cacheLink = CacheLink(
///   store: InMemoryCacheStore(maxSize: 100),
///   defaultPolicy: CachePolicy.cacheFirst,
///   defaultTtl: Duration(minutes: 5),
/// );
///
/// final link = Link.from([
///   DedupeLink(),
///   cacheLink,
///   DioLink('https://api.example.com/graphql'),
/// ]);
/// ```
class CacheLink extends Link {
  /// Creates a cache link.
  ///
  /// [store] is the cache storage backend. Defaults to [InMemoryCacheStore].
  /// [defaultPolicy] is the caching strategy to use when not specified per-request.
  /// [defaultTtl] is the default time-to-live for cached entries.
  CacheLink({
    CacheStore? store,
    this.defaultPolicy = CachePolicy.cacheFirst,
    this.defaultTtl,
  }) : store = store ?? InMemoryCacheStore();

  /// The cache storage backend.
  final CacheStore store;

  /// Default cache policy when not specified in request context.
  final CachePolicy defaultPolicy;

  /// Default TTL for cached entries when not specified in request context.
  final Duration? defaultTtl;

  @override
  Stream<Response> request(Request request, [NextLink? forward]) async* {
    final operationType = request.operation.getOperationType();
    // An event is no answer to the next subscription.
    if (operationType == OperationType.subscription) {
      if (forward != null) yield* forward(request);
      return;
    }

    final policy =
        request.context.entry<CachePolicyEntry>()?.policy ?? defaultPolicy;
    // An old answer would hide that the change was not made.
    if (operationType == OperationType.mutation) {
      if (forward != null && policy != CachePolicy.cacheOnly) {
        yield* forward(request);
      }
      return;
    }

    final ttl = request.context.entry<CacheTtlEntry>()?.ttl ?? defaultTtl;
    final String cacheKey;
    try {
      cacheKey = generateCacheKey(request);
      // jsonEncode has no other way to say that a value is not JSON.
      // ignore: avoid_catching_errors
    } on JsonUnsupportedObjectError {
      // Such as a file upload: without a key it cannot be cached.
      if (forward != null && policy != CachePolicy.cacheOnly) {
        yield* forward(request);
      }
      return;
    }

    switch (policy) {
      case CachePolicy.cacheFirst:
        yield* _cacheFirst(request, forward, cacheKey, ttl);
      case CachePolicy.networkFirst:
        yield* _networkFirst(request, forward, cacheKey, ttl);
      case CachePolicy.cacheOnly:
        yield* _cacheOnly(request, cacheKey);
      case CachePolicy.networkOnly:
        yield* _networkOnly(request, forward, cacheKey, ttl);
      case CachePolicy.cacheAndNetwork:
        yield* _cacheAndNetwork(request, forward, cacheKey, ttl);
    }
  }

  /// Generates a deterministic cache key for a request.
  ///
  /// The key is `<operationName>:<hash>`. The SHA-256 hash covers:
  /// - Operation name
  /// - Printed query document
  /// - JSON-encoded variables, with the keys of every map sorted
  ///
  /// The order of map keys does not change the key. The order of a list does.
  /// A name that is long or has unusual characters is replaced by its hash.
  ///
  /// Throws a [JsonUnsupportedObjectError] when the variables hold a value
  /// that is not JSON, such as a file. [request] sends those without the cache.
  String generateCacheKey(Request request) {
    final operation = request.operation;
    final queryString = printNode(operation.document);
    final variables = request.variables;
    final operationName = operation.operationName ?? '';

    // Create deterministic string representation
    final keyComponents = [
      operationName,
      queryString,
      jsonEncode(
        jsonDecode(
          jsonEncode(variables),
          reviver: (_, value) =>
              value is Map ? SplayTreeMap<String, dynamic>.from(value) : value,
        ),
      ),
    ];

    // Generate SHA-256 hash for compact, collision-resistant key
    return '${_keyPrefix(operationName)}:${_hash(keyComponents.join('|'))}';
  }

  // Hive keys hold 255 bytes, and '#' or no ':' keeps the prefixes apart.
  static String _keyPrefix(String operationName) =>
      RegExp(r'^\w{0,190}$').hasMatch(operationName)
      ? operationName
      : '#${_hash(operationName)}';

  static String _hash(String text) =>
      sha256.convert(utf8.encode(text)).toString();

  /// Cache-first policy: Return cached data if available, otherwise fetch from network.
  Stream<Response> _cacheFirst(
    Request request,
    NextLink? forward,
    String cacheKey,
    Duration? ttl,
  ) async* {
    // Try cache first
    final cached = read(cacheKey);
    if (cached != null) {
      yield Response(
        data: cached.data,
        response: const <String, dynamic>{'fromCache': true},
        context: request.context,
      );
      return;
    }

    // Fallback to network
    yield* _networkOnly(request, forward, cacheKey, ttl);
  }

  /// Network-first policy: Fetch from network first, fallback to cache on error,
  /// except when the request was cancelled or answered with status 401.
  Stream<Response> _networkFirst(
    Request request,
    NextLink? forward,
    String cacheKey,
    Duration? ttl,
  ) async* {
    if (forward == null) {
      yield* _cacheOnly(request, cacheKey);
      return;
    }

    try {
      await for (final r in _networkOnly(request, forward, cacheKey, ttl)) {
        yield r;
      }
    } on DioLinkCanceledException {
      // The caller asked for no answer, so an old one is wrong too.
      rethrow;
    } catch (e) {
      // The server refused this user, so data from before is wrong too.
      if (_statusOf(e) == 401) rethrow;
      // Network error, fallback to cache
      final cached = read(cacheKey);
      if (cached != null) {
        yield Response(
          data: cached.data,
          response: const <String, dynamic>{'fromCache': true},
          context: request.context,
        );
      } else {
        rethrow;
      }
    }
  }

  /// The HTTP status of the response that caused [error], if it had one.
  static int? _statusOf(Object error) => switch (error) {
    // Its own statusCode is null when Dio refused the status.
    DioLinkServerException(:final response) ||
    DioLinkParserException(:final response) => response.statusCode,
    ServerException(:final statusCode) => statusCode,
    _ => null,
  };

  /// Cache-only policy: Only return cached data, never fetch from network.
  Stream<Response> _cacheOnly(Request request, String cacheKey) async* {
    final cached = read(cacheKey);
    if (cached != null) {
      yield Response(
        data: cached.data,
        response: const <String, dynamic>{'fromCache': true},
        context: request.context,
      );
    }
  }

  /// Network-only policy: Always fetch from network, update cache.
  Stream<Response> _networkOnly(
    Request request,
    NextLink? forward,
    String cacheKey,
    Duration? ttl,
  ) async* {
    if (forward != null) {
      await for (final response in forward(request)) {
        _store(cacheKey, response, ttl);
        yield response;
      }
    }
  }

  /// Cache-and-network policy: Return cached data immediately, then fetch and update.
  Stream<Response> _cacheAndNetwork(
    Request request,
    NextLink? forward,
    String cacheKey,
    Duration? ttl,
  ) async* {
    await for (final cached in _cacheOnly(request, cacheKey)) {
      yield cached;
    }

    yield* _networkOnly(request, forward, cacheKey, ttl);
  }

  /// Stores [response], unless it has no data or has GraphQL errors. A cache
  /// hit could not show those errors.
  void _store(String cacheKey, Response response, Duration? ttl) {
    final data = response.data;
    if (data == null || (response.errors?.isNotEmpty ?? false)) return;
    // The response is good, also when the store could not keep it. Not
    // catchError(), which throws for a store that returns a Future<bool>.
    unawaited(
      Future<void>.sync(() => write(cacheKey, data, ttl: ttl)).then<void>(
        (_) {},
        onError: (Object e, StackTrace s) => log(
          'CacheLink: Failed to store a response: $e',
          level: 900,
          stackTrace: s,
        ),
      ),
    );
  }

  /// Reads a cache entry directly by key.
  ///
  /// The data is a copy, so changing it does not change the cache.
  CacheEntry? read(String key) {
    final entry = store.get(key);
    return entry == null
        ? null
        : CacheEntry(
            data: entry.data,
            timestamp: entry.timestamp,
            ttl: entry.ttl,
          );
  }

  /// Writes data to cache directly.
  ///
  /// Returns what [CacheStore.set] returns.
  FutureOr<void> write(
    String key,
    Map<String, dynamic> data, {
    Duration? ttl,
  }) => store.set(
    key,
    CacheEntry(
      data: data,
      timestamp: DateTime.now(),
      ttl: ttl,
    ),
  );

  /// Evicts a specific cache entry. Returns what [CacheStore.delete] returns.
  FutureOr<void> evict(String key) => store.delete(key);

  /// Evicts every entry of the operation [operationName], for all variables.
  ///
  /// Completes when the store has deleted them.
  Future<void> evictOperation(String operationName) async {
    final prefix = '${_keyPrefix(operationName)}:';
    // A copy, because a store may return its live map.
    final keys = store
        .getAll()
        .keys
        .where((k) => k.startsWith(prefix))
        .toList();
    await Future.wait([
      for (final key in keys) Future<void>.sync(() => store.delete(key)),
    ]);
  }

  /// Clears all cache entries. Returns what [CacheStore.clear] returns.
  FutureOr<void> clear() => store.clear();

  /// Returns cache statistics.
  Map<String, dynamic> getStats() {
    return {
      'size': store.size,
      'defaultPolicy': defaultPolicy.toString(),
      'defaultTtl': defaultTtl?.toString() ?? 'none',
    };
  }
}
