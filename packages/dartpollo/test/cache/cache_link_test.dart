// `FutureOr<void>` is the type of CacheStore.set.
// ignore_for_file: avoid_futureor_void

import 'dart:async';

import 'package:dartpollo/cache/cache_context.dart';
import 'package:dartpollo/cache/cache_entry.dart';
import 'package:dartpollo/cache/cache_link.dart';
import 'package:dartpollo/cache/cache_policy.dart';
import 'package:dartpollo/cache/cache_store.dart';
import 'package:dartpollo/cache/in_memory_cache_store.dart';
import 'package:dio/dio.dart' show MultipartFile, RequestOptions;
import 'package:dio/dio.dart' as dio show Response;
import 'package:gql/language.dart';
import 'package:gql_dio_link/gql_dio_link.dart';
import 'package:gql_exec/gql_exec.dart';
import 'package:gql_link/gql_link.dart';
import 'package:test/test.dart';

Request _makeRequest({
  String query = 'query Test { test }',
  String? operationName = 'Test',
  Map<String, dynamic> variables = const {},
  Context context = const Context(),
}) {
  return Request(
    operation: Operation(
      document: parseString(query),
      operationName: operationName,
    ),
    variables: variables,
    context: context,
  );
}

NextLink _mockForward(Map<String, dynamic> data) {
  return (Request request) => Stream.value(
    Response(data: data, response: const {}, context: request.context),
  );
}

NextLink _errorForward(Object error) {
  return (Request request) => Stream.error(error);
}

/// A store as applications write it: every change returns void.
class _PlainStore implements CacheStore {
  final entries = <String, CacheEntry>{};

  @override
  CacheEntry? get(String key) => entries[key];

  @override
  void set(String key, CacheEntry entry) => entries[key] = entry;

  @override
  void delete(String key) => entries.remove(key);

  @override
  void clear() => entries.clear();

  @override
  Map<String, CacheEntry> getAll() => entries;

  @override
  int get size => entries.length;
}

/// A store that finishes its changes later.
class _SlowStore extends CacheStore {
  final entries = <String, CacheEntry>{};

  Future<void> _later(void Function() change) =>
      Future.delayed(const Duration(milliseconds: 5), change);

  @override
  CacheEntry? get(String key) => entries[key];

  @override
  Future<void> set(String key, CacheEntry entry) =>
      _later(() => entries[key] = entry);

  @override
  Future<void> delete(String key) => _later(() => entries.remove(key));

  @override
  Future<void> clear() => _later(entries.clear);

  @override
  Map<String, CacheEntry> getAll() => entries;
}

/// A store that fails to write, in the way of [failure].
class _FullStore extends _PlainStore {
  _FullStore(this.failure);

  final FutureOr<void> Function() failure;

  @override
  FutureOr<void> set(String key, CacheEntry entry) => failure();
}

void main() {
  for (final (name, failure) in <(String, FutureOr<void> Function())>[
    ('that throws', () => throw StateError('full')),
    ('with a Future<void>', () => Future<void>.error(StateError('full'))),
    ('with a Future<bool>', () => Future<bool>.error(StateError('full'))),
  ]) {
    test('a store $name that cannot write does not break the query', () async {
      final link = CacheLink(store: _FullStore(failure));
      final response = await link
          .request(_makeRequest(), _mockForward({'n': 1}))
          .single;
      expect(response.data, {'n': 1});
      // An unhandled error of the store would fail the test here.
      await pumpEventQueue();
    });
  }

  for (final store in [_PlainStore(), _SlowStore()]) {
    test('changes of a ${store.runtimeType} are awaited', () async {
      final link = CacheLink(store: store);

      await link.write('a', {'n': 1});
      await link.write('b', {'n': 2});
      expect(link.read('a')!.data, {'n': 1});
      await link.evict('a');
      expect(link.read('a'), isNull);
      expect(store.size, 1);
      await link.clear();
      expect(store.size, 0);
    });
  }

  group('CacheLink', () {
    late InMemoryCacheStore store;
    late CacheLink cacheLink;

    setUp(() {
      store = InMemoryCacheStore();
      cacheLink = CacheLink(
        store: store,
        defaultTtl: const Duration(minutes: 5),
      );
    });

    void seedCache(String key) => store.set(
      key,
      CacheEntry(data: {'cached': true}, timestamp: DateTime.now()),
    );

    group('constructor', () {
      test('uses InMemoryCacheStore by default', () {
        final link = CacheLink();
        expect(link.store, isA<InMemoryCacheStore>());
      });

      test('defaults to cacheFirst policy', () {
        final link = CacheLink();
        expect(link.defaultPolicy, CachePolicy.cacheFirst);
      });
    });

    group('generateCacheKey', () {
      test('produces deterministic key for same request', () {
        final request = _makeRequest();
        final key1 = cacheLink.generateCacheKey(request);
        final key2 = cacheLink.generateCacheKey(request);

        expect(key1, equals(key2));
      });

      test('produces different keys for different variables', () {
        final request1 = _makeRequest(variables: {'id': '1'});
        final request2 = _makeRequest(variables: {'id': '2'});

        expect(
          cacheLink.generateCacheKey(request1),
          isNot(equals(cacheLink.generateCacheKey(request2))),
        );
      });

      test('produces different keys for different operations', () {
        final request1 = _makeRequest(
          query: 'query A { a }',
          operationName: 'A',
        );
        final request2 = _makeRequest(
          query: 'query B { b }',
          operationName: 'B',
        );

        expect(
          cacheLink.generateCacheKey(request1),
          isNot(equals(cacheLink.generateCacheKey(request2))),
        );
      });

      test('produces different keys for different query texts', () {
        final before = _makeRequest();
        final after = _makeRequest(query: 'query Test { test id }');

        expect(
          cacheLink.generateCacheKey(before),
          isNot(cacheLink.generateCacheKey(after)),
        );
      });

      test('produces the same key for the same query parsed twice', () {
        expect(
          cacheLink.generateCacheKey(_makeRequest()),
          cacheLink.generateCacheKey(_makeRequest()),
        );
      });
    });

    group('responses with GraphQL errors', () {
      Stream<Response> partial(Request request) => Stream.value(
        Response(
          data: const {'partial': true},
          errors: const [GraphQLError(message: 'boom')],
          response: const {},
          context: request.context,
        ),
      );

      for (final policy in CachePolicy.values) {
        if (policy == CachePolicy.cacheOnly) continue;

        test('are returned but not stored with ${policy.name}', () async {
          final request = _makeRequest(
            context: const Context().withCachePolicy(policy),
          );

          final responses = await cacheLink.request(request, partial).toList();

          expect(responses.single.data, {'partial': true});
          expect(responses.single.errors, hasLength(1));
          expect(store.size, 0);
        });
      }

      for (final policy in [
        CachePolicy.networkFirst,
        CachePolicy.networkOnly,
        CachePolicy.cacheAndNetwork,
      ]) {
        test('keep the good entry with ${policy.name}', () async {
          final request = _makeRequest(
            context: const Context().withCachePolicy(policy),
          );
          final key = cacheLink.generateCacheKey(request);
          await cacheLink.write(key, {'good': true});

          await cacheLink.request(request, partial).drain<void>();

          expect(store.get(key)!.data, {'good': true});
        });
      }

      test('with an empty error list are stored', () async {
        final request = _makeRequest();

        await cacheLink
            .request(
              request,
              (request) => Stream.value(
                Response(
                  data: const {'ok': true},
                  errors: const [],
                  response: const {},
                  context: request.context,
                ),
              ),
            )
            .drain<void>();

        expect(store.size, 1);
      });
    });

    group('variables that are not JSON', () {
      for (final policy in CachePolicy.values.where(
        (policy) => policy != CachePolicy.cacheOnly,
      )) {
        test('are sent without the cache with ${policy.name}', () async {
          final file = MultipartFile.fromString('hello', filename: 'a.txt');
          final request = _makeRequest(
            query: r'mutation Up($file: Upload!) { up(file: $file) }',
            operationName: 'Up',
            variables: {'file': file},
            context: const Context().withCachePolicy(policy),
          );
          final sent = <Request>[];

          for (var i = 0; i < 2; i++) {
            final responses = await cacheLink.request(request, (request) {
              sent.add(request);
              return _mockForward({'up': true})(request);
            }).toList();
            expect(responses.single.data, {'up': true});
          }

          expect(sent, hasLength(2));
          expect(sent.first.variables['file'], same(file));
          expect(store.size, 0);
        });
      }

      test('are a miss with cacheOnly, without a request', () async {
        final request = _makeRequest(
          variables: {'file': Object()},
          context: const Context().withCachePolicy(CachePolicy.cacheOnly),
        );

        expect(
          await cacheLink
              .request(request, (_) => fail('sent a request'))
              .toList(),
          isEmpty,
        );
      });

      test('still report a network error', () async {
        final request = _makeRequest(variables: {'file': Object()});

        await expectLater(
          cacheLink.request(request, _errorForward(Exception('offline'))),
          emitsError(isA<Exception>()),
        );
      });
    });

    group('subscriptions', () {
      const subscription = 'subscription Ticks { n }';

      for (final policy in CachePolicy.values) {
        test('subscribe every time with ${policy.name}', () async {
          var subscribed = 0;
          Stream<Response> ticks(Request request) {
            subscribed++;
            return Stream.fromIterable([
              for (final n in [1, 2, 3])
                Response(data: {'n': n}, response: const {}),
            ]);
          }

          final request = _makeRequest(
            query: subscription,
            operationName: 'Ticks',
            context: const Context().withCachePolicy(policy),
          );

          for (var i = 0; i < 2; i++) {
            final events = await cacheLink.request(request, ticks).toList();
            expect(events.map((e) => e.data!['n']), [1, 2, 3]);
          }
          expect(subscribed, 2);
          expect(store.size, 0);
        });
      }

      test('do not end in an old entry when the network fails', () {
        final request = _makeRequest(
          query: subscription,
          operationName: 'Ticks',
          context: const Context().withCachePolicy(CachePolicy.networkFirst),
        );
        seedCache(cacheLink.generateCacheKey(request));

        expect(
          cacheLink.request(request, _errorForward(Exception('lost'))),
          emitsError(isA<Exception>()),
        );
      });
    });

    group('mutations', () {
      Request mutation(CachePolicy policy) => _makeRequest(
        query: 'mutation Like { like }',
        operationName: 'Like',
        context: const Context().withCachePolicy(policy),
      );

      for (final policy in CachePolicy.values) {
        final sends = policy != CachePolicy.cacheOnly;

        test('${sends ? 'are sent' : 'are not sent'} with ${policy.name}, '
            'without the cache', () async {
          var sent = 0;
          Stream<Response> server(Request request) => Stream.value(
            Response(data: {'like': ++sent}, response: const {}),
          );

          final request = mutation(policy);
          for (var i = 1; i <= 2; i++) {
            final responses = await cacheLink.request(request, server).toList();
            expect(responses.map((r) => r.data!['like']), [if (sends) i]);
          }
          expect(sent, sends ? 2 : 0);
          expect(store.size, 0);
        });

        // Older versions stored mutations, also in a file.
        test('ignore an old entry with ${policy.name}', () async {
          final request = mutation(policy);
          seedCache(cacheLink.generateCacheKey(request));

          await expectLater(
            cacheLink.request(request, _errorForward(Exception('lost'))),
            sends ? emitsError(isA<Exception>()) : emitsDone,
          );
        });
      }
    });

    group('cacheFirst policy', () {
      test('returns cached data when available', () async {
        final request = _makeRequest();
        final cacheKey = cacheLink.generateCacheKey(request);

        seedCache(cacheKey);

        final responses = await cacheLink
            .request(request, _mockForward({'network': true}))
            .toList();

        expect(responses, hasLength(1));
        expect(responses.first.data, {'cached': true});
      });

      test('fetches from network when cache miss', () async {
        final request = _makeRequest();

        final responses = await cacheLink
            .request(request, _mockForward({'network': true}))
            .toList();

        expect(responses, hasLength(1));
        expect(responses.first.data, {'network': true});
      });

      test('stores network response in cache', () async {
        final request = _makeRequest();
        final cacheKey = cacheLink.generateCacheKey(request);

        await cacheLink
            .request(request, _mockForward({'network': true}))
            .toList();

        expect(store.get(cacheKey), isNotNull);
        expect(store.get(cacheKey)!.data, {'network': true});
      });
    });

    group('networkFirst policy', () {
      late CacheLink networkFirstLink;

      setUp(() {
        networkFirstLink = CacheLink(
          store: store,
          defaultPolicy: CachePolicy.networkFirst,
        );
      });

      test('returns network data when available', () async {
        final request = _makeRequest();

        final responses = await networkFirstLink
            .request(request, _mockForward({'network': true}))
            .toList();

        expect(responses, hasLength(1));
        expect(responses.first.data, {'network': true});
      });

      test('falls back to cache on network error', () async {
        final request = _makeRequest();
        final cacheKey = networkFirstLink.generateCacheKey(request);

        seedCache(cacheKey);

        final responses = await networkFirstLink
            .request(request, _errorForward(Exception('Network error')))
            .toList();

        expect(responses, hasLength(1));
        expect(responses.first.data, {'cached': true});
      });

      test('throws for a cancelled request instead of using the cache', () {
        final request = _makeRequest();
        seedCache(networkFirstLink.generateCacheKey(request));

        expect(
          networkFirstLink.request(
            request,
            _errorForward(
              const DioLinkCanceledException(
                originalException: null,
                originalStackTrace: null,
              ),
            ),
          ),
          emitsInOrder([
            emitsError(isA<DioLinkCanceledException>()),
            emitsDone,
          ]),
        );
      });

      group('with an HTTP status', () {
        final options = RequestOptions();
        DioLinkServerException serverError(int status) =>
            DioLinkServerException(
              response: dio.Response<dynamic>(
                requestOptions: options,
                statusCode: status,
              ),
              parsedResponse: null,
            );

        for (final error in [
          serverError(401),
          DioLinkParserException(
            originalException: null,
            originalStackTrace: null,
            response: dio.Response<dynamic>(
              requestOptions: options,
              statusCode: 401,
            ),
          ),
          const ServerException(statusCode: 401),
        ]) {
          test('401, throws the ${error.runtimeType}', () async {
            final request = _makeRequest();
            final key = networkFirstLink.generateCacheKey(request);
            seedCache(key);

            await expectLater(
              networkFirstLink.request(request, _errorForward(error)),
              emitsInOrder([emitsError(same(error)), emitsDone]),
            );
            expect(networkFirstLink.read(key), isNotNull);
          });
        }

        test('500, falls back to cache', () async {
          final request = _makeRequest();
          seedCache(networkFirstLink.generateCacheKey(request));

          final responses = await networkFirstLink
              .request(request, _errorForward(serverError(500)))
              .toList();

          expect(responses.single.data, {'cached': true});
        });
      });

      test('rethrows error when no cache available', () {
        final request = _makeRequest();

        expect(
          () => networkFirstLink
              .request(request, _errorForward(Exception('Network error')))
              .toList(),
          throwsException,
        );
      });

      test('falls back to cache when forward is null', () async {
        final request = _makeRequest();
        final cacheKey = networkFirstLink.generateCacheKey(request);

        seedCache(cacheKey);

        final responses = await networkFirstLink.request(request).toList();

        expect(responses, hasLength(1));
        expect(responses.first.data, {'cached': true});
      });
    });

    group('cacheOnly policy', () {
      late CacheLink cacheOnlyLink;

      setUp(() {
        cacheOnlyLink = CacheLink(
          store: store,
          defaultPolicy: CachePolicy.cacheOnly,
        );
      });

      test('returns cached data', () async {
        final request = _makeRequest();
        final cacheKey = cacheOnlyLink.generateCacheKey(request);

        seedCache(cacheKey);

        final responses = await cacheOnlyLink.request(request).toList();

        expect(responses, hasLength(1));
        expect(responses.first.data, {'cached': true});
      });

      test('returns empty stream when no cache', () async {
        final request = _makeRequest();

        final responses = await cacheOnlyLink.request(request).toList();

        expect(responses, isEmpty);
      });
    });

    group('networkOnly policy', () {
      late CacheLink networkOnlyLink;

      setUp(() {
        networkOnlyLink = CacheLink(
          store: store,
          defaultPolicy: CachePolicy.networkOnly,
        );
      });

      test('always fetches from network', () async {
        final request = _makeRequest();
        final cacheKey = networkOnlyLink.generateCacheKey(request);

        // Pre-populate cache
        seedCache(cacheKey);

        final responses = await networkOnlyLink
            .request(request, _mockForward({'network': true}))
            .toList();

        expect(responses, hasLength(1));
        expect(responses.first.data, {'network': true});
      });

      test('updates cache with network response', () async {
        final request = _makeRequest();
        final cacheKey = networkOnlyLink.generateCacheKey(request);

        await networkOnlyLink
            .request(request, _mockForward({'fresh': true}))
            .toList();

        expect(store.get(cacheKey)!.data, {'fresh': true});
      });
    });

    group('cacheAndNetwork policy', () {
      late CacheLink cacheAndNetworkLink;

      setUp(() {
        cacheAndNetworkLink = CacheLink(
          store: store,
          defaultPolicy: CachePolicy.cacheAndNetwork,
        );
      });

      test('yields cached then network data', () async {
        final request = _makeRequest();
        final cacheKey = cacheAndNetworkLink.generateCacheKey(request);

        seedCache(cacheKey);

        final responses = await cacheAndNetworkLink
            .request(request, _mockForward({'network': true}))
            .toList();

        expect(responses, hasLength(2));
        expect(responses[0].data, {'cached': true});
        expect(responses[1].data, {'network': true});
      });

      test('yields only network data when no cache', () async {
        final request = _makeRequest();

        final responses = await cacheAndNetworkLink
            .request(request, _mockForward({'network': true}))
            .toList();

        expect(responses, hasLength(1));
        expect(responses.first.data, {'network': true});
      });
    });

    group('context overrides', () {
      test('respects per-request cache policy override', () async {
        // Default is cacheFirst, but override to networkOnly
        final request = _makeRequest(
          context: const Context().withCachePolicy(CachePolicy.networkOnly),
        );
        final cacheKey = cacheLink.generateCacheKey(request);

        seedCache(cacheKey);

        final responses = await cacheLink
            .request(request, _mockForward({'network': true}))
            .toList();

        // networkOnly ignores cache
        expect(responses.first.data, {'network': true});
      });

      test('respects per-request TTL override', () async {
        final request = _makeRequest(
          context: const Context().withCacheTtl(const Duration(hours: 1)),
        );
        final cacheKey = cacheLink.generateCacheKey(request);

        await cacheLink.request(request, _mockForward({'data': true})).toList();

        final entry = store.get(cacheKey)!;
        expect(entry.ttl, const Duration(hours: 1));
      });
    });

    group('direct cache management', () {
      test('read returns cache entry', () {
        cacheLink.write('key', {'data': true});
        final entry = cacheLink.read('key');

        expect(entry, isNotNull);
        expect(entry!.data, {'data': true});
      });

      test('write stores data with ttl', () {
        cacheLink.write('key', {
          'data': true,
        }, ttl: const Duration(minutes: 10));
        final entry = cacheLink.read('key');

        expect(entry!.ttl, const Duration(minutes: 10));
      });

      test('evict removes entry', () {
        cacheLink
          ..write('key', {'data': true})
          ..evict('key');

        expect(cacheLink.read('key'), isNull);
      });

      test('clear removes all entries', () {
        cacheLink
          ..write('key1', {'a': 1})
          ..write('key2', {'b': 2})
          ..clear();

        expect(store.size, 0);
      });

      test('getStats returns statistics', () {
        cacheLink.write('key', {'data': true});
        final stats = cacheLink.getStats();

        expect(stats['size'], 1);
        expect(stats['defaultPolicy'], contains('cacheFirst'));
        expect(stats['defaultTtl'], '0:05:00.000000');
      });
    });
  });
}
