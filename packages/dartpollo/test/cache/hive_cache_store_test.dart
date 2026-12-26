import 'dart:io';

import 'package:dartpollo/cache/cache_entry.dart';
import 'package:dartpollo/cache/hive_cache_store.dart';
import 'package:hive_ce/hive.dart';
import 'package:test/test.dart';

void main() {
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('hive_test_');
    Hive.init(tempDir.path);
  });

  tearDown(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('HiveCacheStore', () {
    late HiveCacheStore store;

    setUp(() async {
      store = await HiveCacheStore.open('test_cache');
    });

    tearDown(() async {
      // HiveCacheStore.close() is idempotent, so this is safe even if the
      // test has already closed the box.
      await store.close();
    });

    group('open', () {
      test('opens existing box', () async {
        await store.set(
          'key',
          CacheEntry(data: {'a': 1}, timestamp: DateTime.now()),
        );
        await store.close();

        final reopened = await HiveCacheStore.open('test_cache');
        expect(reopened.get('key'), isNotNull);
        expect(reopened.get('key')!.data, {'a': 1});
        await reopened.close();
      });
    });

    group('basic operations', () {
      test('get returns null for non-existent key', () {
        expect(store.get('nonexistent'), isNull);
      });

      test('set and get stores and retrieves entry', () {
        final entry = CacheEntry(
          data: {'key': 'value'},
          timestamp: DateTime.now(),
        );

        store.set('test', entry);
        final retrieved = store.get('test');

        expect(retrieved, isNotNull);
        expect(retrieved!.data, {'key': 'value'});
      });

      test('set overwrites existing entry', () {
        final entry1 = CacheEntry(
          data: {'key': 'value1'},
          timestamp: DateTime.now(),
        );
        final entry2 = CacheEntry(
          data: {'key': 'value2'},
          timestamp: DateTime.now(),
        );

        store
          ..set('test', entry1)
          ..set('test', entry2);

        expect(store.get('test')!.data, {'key': 'value2'});
      });

      test('delete removes entry', () {
        final entry = CacheEntry(
          data: {'key': 'value'},
          timestamp: DateTime.now(),
        );

        store
          ..set('test', entry)
          ..delete('test');

        expect(store.get('test'), isNull);
      });
    });

    group('TTL expiration', () {
      test('get returns null for expired entry', () {
        final entry = CacheEntry(
          data: {'key': 'value'},
          timestamp: DateTime.now().subtract(const Duration(minutes: 10)),
          ttl: const Duration(minutes: 5),
        );

        store.set('test', entry);
        expect(store.get('test'), isNull);
      });

      test('get returns entry that has not expired', () {
        final entry = CacheEntry(
          data: {'key': 'value'},
          timestamp: DateTime.now(),
          ttl: const Duration(minutes: 5),
        );

        store.set('test', entry);
        expect(store.get('test'), isNotNull);
      });

      test('evictExpired removes all expired entries', () {
        final validEntry = CacheEntry(
          data: {'valid': 'data'},
          timestamp: DateTime.now(),
          ttl: const Duration(minutes: 5),
        );
        final expiredEntry = CacheEntry(
          data: {'expired': 'data'},
          timestamp: DateTime.now().subtract(const Duration(minutes: 10)),
          ttl: const Duration(minutes: 5),
        );

        store
          ..set('valid', validEntry)
          ..set('expired', expiredEntry)
          ..evictExpired();

        expect(store.get('valid'), isNotNull);
        expect(store.get('expired'), isNull);
        expect(store.size, 1);
      });
    });

    group('getAll', () {
      test('returns all non-expired entries', () {
        final validEntry = CacheEntry(
          data: {'a': 1},
          timestamp: DateTime.now(),
        );
        final expiredEntry = CacheEntry(
          data: {'expired': 'data'},
          timestamp: DateTime.now().subtract(const Duration(minutes: 10)),
          ttl: const Duration(minutes: 5),
        );

        store
          ..set('valid', validEntry)
          ..set('expired', expiredEntry);

        final all = store.getAll();

        expect(all.length, 1);
        expect(all.containsKey('valid'), isTrue);
        expect(all.containsKey('expired'), isFalse);
      });

      test('returns unmodifiable map', () {
        store.set(
          'key',
          CacheEntry(data: {'a': 1}, timestamp: DateTime.now()),
        );
        final all = store.getAll();

        expect(
          () => all['new'] = CacheEntry(data: {}, timestamp: DateTime.now()),
          throwsUnsupportedError,
        );
      });
    });

    group('size', () {
      test('returns 0 for empty store', () {
        expect(store.size, 0);
      });

      test('returns correct count excluding expired', () {
        store
          ..set(
            'valid',
            CacheEntry(data: {'a': 1}, timestamp: DateTime.now()),
          )
          ..set(
            'expired',
            CacheEntry(
              data: {'b': 2},
              timestamp: DateTime.now().subtract(const Duration(minutes: 10)),
              ttl: const Duration(minutes: 5),
            ),
          );

        expect(store.size, 1);
      });
    });

    group('contains', () {
      test('returns true for existing non-expired entry', () {
        store.set(
          'key',
          CacheEntry(data: {'a': 1}, timestamp: DateTime.now()),
        );
        expect(store.contains('key'), isTrue);
      });

      test('returns false for non-existent key', () {
        expect(store.contains('nonexistent'), isFalse);
      });

      test('returns false for expired entry', () {
        store.set(
          'expired',
          CacheEntry(
            data: {'a': 1},
            timestamp: DateTime.now().subtract(const Duration(minutes: 10)),
            ttl: const Duration(minutes: 5),
          ),
        );
        expect(store.contains('expired'), isFalse);
      });
    });

    group('damaged entries', () {
      final good = CacheEntry(data: {'good': 1}, timestamp: DateTime(2020));
      final now = DateTime.now().toIso8601String();
      final damaged = <String, Object>{
        'no timestamp': {'data': <String, Object>{}},
        'no data': {'timestamp': now},
        'data that is no map': {'data': 'x', 'timestamp': now},
        'a timestamp that is no text': {
          'data': <String, Object>{},
          'timestamp': 1,
        },
        'a timestamp that is no date': {
          'data': <String, Object>{},
          'timestamp': 'y',
        },
        'a ttl that is no number': {
          'data': <String, Object>{},
          'timestamp': now,
          'ttl': 'z',
        },
        'a value that is no map': 'text',
      };

      // The box as something else left it: 'bad' and the number 1 are damaged.
      Future<HiveCacheStore> openWith(Object value) async {
        final box = await Hive.openBox<dynamic>('damaged');
        await box.putAll({
          'bad': value,
          1: value,
          '1': good.toJson(),
          'good': good.toJson(),
        });
        await box.close();
        return await HiveCacheStore.open('damaged');
      }

      for (final MapEntry(key: name, :value) in damaged.entries) {
        test('$name is a miss and is removed', () async {
          var store = await openWith(value);
          expect(store.size, 2);
          expect(store.contains('bad'), isFalse);
          expect(store.get('bad'), isNull);
          expect(store.getStats()['totalKeys'], 3);
          expect(store.getAll(), {'1': good, 'good': good});
          expect(store.getStats()['totalKeys'], 2);
          await store.close();

          store = await openWith(value)
            ..evictExpired();
          await store.close();
          store = await HiveCacheStore.open('damaged');
          expect(store.getStats()['totalKeys'], 2);
          expect(store.get('1'), good);
          expect(store.get('good'), good);
        });
      }

      test('a closed store still says that it is closed', () async {
        await store.close();
        expect(() => store.get('key'), throwsA(isA<HiveError>()));
        expect(store.getAll, throwsA(isA<HiveError>()));
      });
    });

    group('compact', () {
      test('compacts without error', () async {
        await store.set(
          'key1',
          CacheEntry(data: {'a': 1}, timestamp: DateTime.now()),
        );
        await store.set(
          'key2',
          CacheEntry(data: {'b': 2}, timestamp: DateTime.now()),
        );
        await store.delete('key1');

        await expectLater(store.compact(), completes);
      });
    });

    group('getStats', () {
      test('returns correct statistics', () {
        store.set(
          'key',
          CacheEntry(data: {'a': 1}, timestamp: DateTime.now()),
        );

        final stats = store.getStats();

        expect(stats['size'], 1);
        expect(stats['totalKeys'], 1);
        expect(stats['boxName'], 'test_cache');
        expect(stats['isOpen'], isTrue);
      });
    });

    test('toString includes statistics', () {
      store.set(
        'key',
        CacheEntry(data: {'a': 1}, timestamp: DateTime.now()),
      );

      final str = store.toString();

      expect(str, contains('HiveCacheStore'));
      expect(str, contains('test_cache'));
      expect(str, contains('size: 1'));
    });
  });
}
