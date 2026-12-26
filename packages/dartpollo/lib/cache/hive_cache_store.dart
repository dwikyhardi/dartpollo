// `FutureOr<void>` lets a subclass return either void or a future.
// ignore_for_file: avoid_futureor_void

import 'dart:async';
import 'dart:developer';

import 'package:hive_ce/hive.dart';

import 'cache_entry.dart';
import 'cache_store.dart';

/// Persistent cache store implementation using Hive.
///
/// This store provides persistent storage for cache entries using Hive,
/// a fast, lightweight NoSQL database for Dart and Flutter.
///
/// Features:
/// - Persistent storage (survives app restarts)
/// - Fast O(1) lookups, inserts, and deletes
/// - Automatic expiration of TTL-based entries
/// - Lazy box opening for better performance
///
/// Requirements:
/// - Application must initialize Hive before using this store
/// - For Flutter: Use path_provider to get a writable directory
/// - For Dart: Use Hive.init() with a valid directory path
///
/// Example:
/// ```dart
/// // Initialize Hive (once in your app)
/// Hive.init('/path/to/app/data');
///
/// // Open the store
/// final store = await HiveCacheStore.open('dartpollo_cache');
///
/// // Use with DartpolloCachedClient
/// final client = DartpolloCachedClient(
///   'https://api.example.com/graphql',
///   cacheStore: store,
/// );
///
/// // Close when done (optional, but recommended)
/// await store.close();
/// ```
class HiveCacheStore implements CacheStore {
  /// Creates a Hive cache store with an already-opened box.
  ///
  /// Use [HiveCacheStore.open] instead for most cases.
  HiveCacheStore._(this._box);

  /// The underlying Hive box for storage.
  final Box<Map<dynamic, dynamic>> _box;

  Box<Map<dynamic, dynamic>> get _storageBox =>
      _box.isOpen ? _box : throw HiveError('Hive box is not open');

  /// Opens or creates a Hive cache store.
  ///
  /// [boxName] is the name of the Hive box to use for storage.
  /// Each box is a separate storage namespace.
  ///
  /// Throws [HiveError] if Hive is not initialized or if there's an error
  /// opening the box.
  ///
  /// Example:
  /// ```dart
  /// final store = await HiveCacheStore.open('my_cache');
  /// ```
  static Future<HiveCacheStore> open(String boxName) async {
    final box = await Hive.openBox<Map<dynamic, dynamic>>(boxName);
    return HiveCacheStore._(box);
  }

  @override
  CacheEntry? get(String key) {
    final entry = _read(key);
    if (entry == null || entry.isExpired) {
      _drop([key]);
      return null;
    }
    return entry;
  }

  /// The entry at [key], or null when there is none or it is damaged.
  CacheEntry? _read(Object? key) {
    final box = _storageBox;
    try {
      final json = box.get(key);
      return json == null
          ? null
          : CacheEntry.fromJson(Map<String, dynamic>.from(json));
    } on Object catch (e, s) {
      // A value of the wrong type or range. Anything else, such as a full
      // stack, says nothing about the entry.
      if (e is! Exception && e is! TypeError && e is! ArgumentError) rethrow;
      log(
        'HiveCacheStore: Failed to deserialize cache entry for key "$key": $e',
        level: 900,
        stackTrace: s,
      );
      return null;
    }
  }

  /// Reads see the entry at once. The future completes when it is on disk, or
  /// with an error when it could not be written.
  @override
  FutureOr<void> set(String key, CacheEntry entry) =>
      _storageBox.put(key, entry.toJson());

  /// The entry is gone at once. The future completes when it is gone from disk.
  @override
  FutureOr<void> delete(String key) => _storageBox.delete(key);

  /// Reads see an empty store at once. The future completes when the file is
  /// empty.
  @override
  FutureOr<void> clear() {
    final box = _storageBox;
    // Box.clear() keeps the entries readable until the file is empty.
    // deleteAll() hides them now. When it fails, the result of clear() counts.
    box.deleteAll(box.keys.toList()).ignore();
    final Future<void> cleared = box.clear();
    return cleared;
  }

  /// Removes entries that a read found to be expired or damaged. A read cannot
  /// report that this failed, and the next read tries again.
  void _drop(Iterable<Object?> keys) => unawaited(
    _storageBox.deleteAll(keys).catchError((Object e, StackTrace s) {
      log(
        'HiveCacheStore: Failed to remove cache entries: $e',
        level: 900,
        stackTrace: s,
      );
    }),
  );

  @override
  Map<String, CacheEntry> getAll() {
    final (entries, deadKeys) = _scan();
    _drop(deadKeys);

    return Map.unmodifiable(entries);
  }

  /// Splits stored entries into live ones and the keys of expired or damaged
  /// ones. Those are the keys of the box, which need not be text.
  (Map<String, CacheEntry>, List<Object?>) _scan() {
    final entries = <String, CacheEntry>{};
    final deadKeys = <Object?>[];

    for (final Object? key in _storageBox.keys) {
      final entry = _read(key);
      if (entry == null || entry.isExpired) {
        deadKeys.add(key);
      } else {
        entries[key.toString()] = entry;
      }
    }

    return (entries, deadKeys);
  }

  @override
  int get size => _scan().$1.length;

  @override
  bool contains(String key) => get(key) != null;

  @override
  void evictExpired() => _drop(_scan().$2);

  /// Whether the underlying Hive box is currently open.
  bool get isOpen => _box.isOpen;

  /// Closes the underlying Hive box.
  ///
  /// Call this when you're done with the store to release resources.
  /// After closing, the store cannot be used anymore.
  ///
  /// This method is idempotent: calling it on an already-closed store is a
  /// no-op and will not throw.
  ///
  /// Example:
  /// ```dart
  /// await store.close();
  /// ```
  Future<void> close() async {
    if (!_box.isOpen) return;
    await _box.close();
  }

  /// Compacts the underlying Hive box to reclaim disk space.
  ///
  /// This is useful after deleting many entries to reduce the file size.
  ///
  /// Example:
  /// ```dart
  /// await store.compact();
  /// ```
  Future<void> compact() async {
    await _storageBox.compact();
  }

  /// Returns statistics about the cache.
  ///
  /// Useful for monitoring and debugging.
  Map<String, dynamic> getStats() {
    return {
      'size': size,
      'totalKeys': _storageBox.length,
      'boxName': _storageBox.name,
      'isOpen': _storageBox.isOpen,
      'path': _storageBox.path,
    };
  }

  @override
  String toString() {
    final stats = getStats();
    return 'HiveCacheStore(boxName: ${stats['boxName']}, size: ${stats['size']}, totalKeys: ${stats['totalKeys']})';
  }
}
