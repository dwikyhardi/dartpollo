import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dartpollo/cache/cache_context.dart';
import 'package:dartpollo/cache/cache_entry.dart';
import 'package:dartpollo/cache/cache_link.dart';
import 'package:dartpollo/cache/cache_policy.dart';
import 'package:dartpollo/cache/hive_cache_store.dart';
import 'package:dartpollo/cache/in_memory_cache_store.dart';
import 'package:dartpollo/cached_client.dart';
import 'package:dartpollo_annotation/schema/graphql_response.dart';
import 'package:dio/dio.dart' show CancelToken, MultipartFile;
import 'package:gql_dio_link/gql_dio_link.dart';
import 'package:gql_exec/gql_exec.dart';
import 'package:gql_link/gql_link.dart';
import 'package:hive_ce/hive.dart';
import 'package:test/test.dart';

import 'helpers/test_helpers.dart';

void main() {
  group('DartpolloCachedClient', () {
    late InMemoryCacheStore store;
    late CacheLink cacheLink;
    late DartpolloCachedClient client;

    setUp(() {
      store = InMemoryCacheStore();
      cacheLink = CacheLink(
        store: store,
        defaultTtl: const Duration(minutes: 5),
      );
      final mockLink = CapturingLink(data: {'hello': 'world'});
      final link = Link.from([cacheLink, mockLink]);
      client = DartpolloCachedClient.fromLink(link, cacheLink: cacheLink);
    });

    group('execute', () {
      test('returns parsed response', () async {
        final response = await client.execute(SimpleQuery());

        expect(response, isA<GraphQLResponse<Map<String, dynamic>>>());
        expect(response.data, {'hello': 'world'});
      });

      test('caches response after execute', () async {
        await client.execute(SimpleQuery());

        expect(store.size, 1);
      });
    });

    group('stream', () {
      test('returns stream of responses', () async {
        final responses = await client.stream(SimpleQuery()).toList();

        expect(responses, isNotEmpty);
        expect(responses.first.data, {'hello': 'world'});
      });
    });

    group('readCache', () {
      test('returns null when not cached', () async {
        final result = await client.readCache(SimpleQuery());
        expect(result, isNull);
      });

      test('returns cached data after execute', () async {
        await client.execute(SimpleQuery());

        final result = await client.readCache(SimpleQuery());
        expect(result, {'hello': 'world'});
      });
    });

    group('writeCache', () {
      test('writes data to cache', () async {
        await client.writeCache(SimpleQuery(), {'custom': 'data'});

        final result = await client.readCache(SimpleQuery());
        expect(result, {'custom': 'data'});
      });
    });

    group('evictCache', () {
      test('removes cached data for query', () async {
        await client.execute(SimpleQuery());
        expect(store.size, 1);

        await client.evictCache(SimpleQuery());
        expect(store.size, 0);
      });
    });

    group('clearCache', () {
      test('removes all cached data', () async {
        await client.execute(SimpleQuery());
        await client.execute(TestQueryWithVars(const {'id': '1'}));

        expect(store.size, 2);

        await client.clearCache();
        expect(store.size, 0);
      });
    });

    group('getCacheStats', () {
      test('returns statistics', () {
        final stats = client.getCacheStats();

        expect(stats['size'], 0);
        expect(stats['defaultPolicy'], contains('cacheFirst'));
        expect(stats['defaultTtl'], '0:05:00.000000');
      });
    });

    group('cacheStore', () {
      test('returns the underlying cache store', () {
        expect(client.cacheStore, same(store));
      });
    });

    group('dispose', () {
      test('dispose on fromLink client does not throw', () {
        expect(() => client.dispose(), returnsNormally);
      });
    });

    group('changed query', () {
      test('has its own entry for reads, writes and evictions', () async {
        final before = SimpleQuery();
        final after = SimpleQuery('query Simple { hello id }');

        await client.execute(before);
        expect(await client.readCache(after), isNull);

        await client.writeCache(after, {'hello': 'world', 'id': 1});
        expect(await client.readCache(before), {'hello': 'world'});

        await client.evictCache(after);
        expect(await client.readCache(before), {'hello': 'world'});
      });

      test('misses an entry that an older version kept in Hive', () async {
        final dir = Directory.systemTemp.createTempSync('cached_client_');
        Hive.init(dir.path);
        addTearDown(() async {
          await Hive.close();
          dir.deleteSync(recursive: true);
        });
        // The older key held the type name of the document, not its text.
        final oldKey = sha256
            .convert(utf8.encode("Simple|Instance of 'DocumentNode'|{}"))
            .toString();
        final written = await HiveCacheStore.open('cache')
          ..set(
            oldKey,
            CacheEntry(data: {'hello': 'old'}, timestamp: DateTime.now()),
          );
        await written.close();

        final hive = await HiveCacheStore.open('cache');
        expect(hive.get(oldKey), isNotNull);
        final link = CacheLink(store: hive);
        final server = CapturingLink(data: {'hello': 'new'});
        final reopened = DartpolloCachedClient.fromLink(
          Link.from([link, server]),
          cacheLink: link,
        );

        expect(await reopened.readCache(SimpleQuery()), isNull);
        final response = await reopened.execute(SimpleQuery());
        expect(response.data, {'hello': 'new'});
        expect(server.capturedRequest, isNotNull);
        expect(await reopened.readCache(SimpleQuery()), {'hello': 'new'});
      });
    });

    test('throws for a cancelled request that has a cached answer', () async {
      final cached = DartpolloCachedClient(
        'http://127.0.0.1:9/graphql',
        defaultCachePolicy: CachePolicy.networkFirst,
      );
      addTearDown(cached.dispose);
      await cached.writeCache(SimpleQuery(), {'hello': 'old'});

      // Nothing listens there: any other network error still uses the cache.
      expect((await cached.execute(SimpleQuery())).data, {'hello': 'old'});
      await expectLater(
        cached.execute(
          SimpleQuery(),
          context: const Context().withCancelToken(CancelToken()..cancel()),
        ),
        throwsA(isA<DioLinkCanceledException>()),
      );
    });

    test('sends a file, with and without the cache turned off', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final types = <String?>[];
      server.listen((request) async {
        types.add(request.headers.contentType?.mimeType);
        await request.drain<void>();
        request.response.headers.contentType = ContentType.json;
        request.response.write('{"data": {"up": true}}');
        await request.response.close();
      });
      final uploader = DartpolloCachedClient(
        'http://127.0.0.1:${server.port}/graphql',
      );
      addTearDown(uploader.dispose);

      for (final context in [
        const Context().withoutCache(),
        const Context(),
      ]) {
        final upload = TestQueryWithVars({
          'file': MultipartFile.fromString('hello', filename: 'a.txt'),
        });
        final response = await uploader.execute(upload, context: context);
        expect(response.data, {'up': true});
      }
      expect(types, ['multipart/form-data', 'multipart/form-data']);
    });
  });
}
