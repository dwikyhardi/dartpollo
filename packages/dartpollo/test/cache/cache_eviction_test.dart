import 'dart:io';

import 'package:dartpollo/cache/cache_entry.dart';
import 'package:dartpollo/cache/cache_link.dart';
import 'package:dartpollo/cache/cache_policy.dart';
import 'package:dartpollo/cache/cache_store.dart';
import 'package:dartpollo/cache/hive_cache_store.dart';
import 'package:dartpollo/cache/in_memory_cache_store.dart';
import 'package:dartpollo/cached_client.dart';
import 'package:gql/language.dart';
import 'package:gql_exec/gql_exec.dart';
import 'package:gql_link/gql_link.dart';
import 'package:hive_ce/hive.dart';
import 'package:test/test.dart';

import '../helpers/test_helpers.dart';

Request _request(String? name, [Map<String, dynamic> variables = const {}]) =>
    Request(
      operation: Operation(
        document: parseString('query Test { test }'),
        operationName: name,
      ),
      variables: variables,
    );

/// A store that returns its live map.
class _LiveStore extends CacheStore {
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
}

class _Filter {
  Map<String, dynamic> toJson() => {'b': 2, 'a': 1};
}

/// Data with a nested map and list, new for every call.
Map<String, dynamic> _data() => {
  'user': <String, dynamic>{
    'name': 'Ann',
    'tags': <dynamic>['a'],
  },
};

void _edit(Map<String, dynamic> data) {
  final user = data['user'] as Map<String, dynamic>;
  user['name'] = 'Bob';
  (user['tags'] as List<dynamic>).add('b');
}

void main() {
  group('cache key', () {
    final link = CacheLink();

    test('starts with the operation name', () {
      expect(
        link.generateCacheKey(_request('GetUser')),
        startsWith('GetUser:'),
      );
    });

    test('ignores the order of map keys at every depth', () {
      expect(
        link.generateCacheKey(
          _request('A', {
            'x': 1,
            'in': {
              'a': 1,
              'list': [
                {'c': 1, 'd': 2},
              ],
            },
          }),
        ),
        link.generateCacheKey(
          _request('A', {
            'in': {
              'list': [
                {'d': 2, 'c': 1},
              ],
              'a': 1,
            },
            'x': 1,
          }),
        ),
      );
    });

    test('keeps the order of a list', () {
      expect(
        link.generateCacheKey(
          _request('A', {
            'ids': [1, 2],
          }),
        ),
        isNot(
          link.generateCacheKey(
            _request('A', {
              'ids': [2, 1],
            }),
          ),
        ),
      );
    });

    test('uses toJson of a value', () {
      expect(
        link.generateCacheKey(_request('A', {'f': _Filter()})),
        link.generateCacheKey(
          _request('A', {
            'f': {'a': 1, 'b': 2},
          }),
        ),
      );
    });
  });

  group('evictOperation', () {
    test('removes all variables of that operation only', () async {
      final store = _LiveStore();
      final link = CacheLink(store: store);
      final kept = link.generateCacheKey(_request('GetUsers'));
      for (final key in [
        link.generateCacheKey(_request('GetUser', {'id': 1})),
        link.generateCacheKey(_request('GetUser', {'id': 2})),
        kept,
      ]) {
        await link.write(key, {});
      }

      await link.evictOperation('GetUser');

      expect(store.entries.keys, [kept]);
    });

    for (final (kind, name, other) in [
      ('no name', null, 'A'),
      ('a name with a colon', 'a:b', 'a'),
      ('a non-ASCII name', 'é' * 200, 'é' * 201),
    ]) {
      test('works with $kind', () async {
        final store = InMemoryCacheStore();
        final link = CacheLink(store: store);
        final key = link.generateCacheKey(_request(name));
        final kept = link.generateCacheKey(_request(other));
        await link.write(key, {});
        await link.write(kept, {});

        await link.evictOperation(name ?? '');

        expect(store.getAll().keys, [kept]);
      });
    }

    test('removes entries of a client', () async {
      final link = CacheLink();
      final client = DartpolloCachedClient.fromLink(
        Link.from([
          link,
          CapturingLink(data: {'hello': 'world'}),
        ]),
        cacheLink: link,
      );
      await client.execute(TestQueryWithVars(const {'id': '1'}));
      await client.execute(TestQueryWithVars(const {'id': '2'}));
      await client.execute(SimpleQuery());

      await client.evictOperation('TestQuery');

      expect(link.store.size, 1);
      expect(await client.readCache(SimpleQuery()), isNotNull);
    });

    test('works with a reopened Hive store and very long names', () async {
      final dir = Directory.systemTemp.createTempSync('cache_eviction_');
      Hive.init(dir.path);
      addTearDown(() async {
        await Hive.close();
        dir.deleteSync(recursive: true);
      });
      Future<(HiveCacheStore, CacheLink)> reopen() async {
        await Hive.close();
        final store = await HiveCacheStore.open('cache');
        return (store, CacheLink(store: store));
      }

      final long = 'Get${'x' * 400}';
      final names = ['GetUser', long, '${long}y'];
      var (store, link) = await reopen();
      final keys = [
        for (final name in names) link.generateCacheKey(_request(name)),
      ];
      for (final key in keys) {
        await link.write(key, {'n': 1});
      }

      (store, link) = await reopen();
      expect(store.getAll().keys, unorderedEquals(keys));
      await link.evictOperation(long);

      (store, link) = await reopen();
      expect(store.getAll().keys, unorderedEquals([keys[0], keys[2]]));
      await link.evictOperation('GetUser');

      (store, link) = await reopen();
      expect(store.getAll().keys, [keys[2]]);
    });
  });

  group('the stored entry does not change when you edit', () {
    late CacheLink link;
    final request = _request('A');
    late String key;

    setUp(() {
      link = CacheLink();
      key = link.generateCacheKey(request);
    });

    Stream<Response> server(Request request) =>
        Stream.value(Response(data: _data(), response: const {}));

    test('a network response', () async {
      final response = await link.request(request, server).single;
      _edit(response.data!);
      expect(link.store.get(key)!.data, _data());
    });

    for (final policy in [
      CachePolicy.cacheFirst,
      CachePolicy.cacheOnly,
      CachePolicy.networkFirst,
    ]) {
      test('a cache hit with ${policy.name}', () async {
        final hitLink = CacheLink(store: link.store, defaultPolicy: policy);
        await hitLink.write(key, _data());

        final response = await hitLink
            .request(request, (_) => Stream.error(StateError('offline')))
            .single;
        expect(response.response, {'fromCache': true});
        _edit(response.data!);

        expect(link.store.get(key)!.data, _data());
      });
    }

    test('a map from read', () async {
      await link.write(key, _data());
      _edit(link.read(key)!.data);
      expect(link.read(key)!.data, _data());
    });

    test('the map given to write', () async {
      final data = _data();
      await link.write(key, data);
      _edit(data);
      expect(link.read(key)!.data, _data());
    });
  });
}
