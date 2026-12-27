// ignore_for_file: unintended_html_in_doc_comment

import 'package:collection/collection.dart';

/// Represents a cached entry with metadata.
///
/// Each cache entry contains the cached data along with timing information
/// to support TTL (Time To Live) expiration.
class CacheEntry {
  /// Creates a cache entry.
  ///
  /// [data] is the cached GraphQL response data. The entry keeps a copy of its
  /// maps and lists.
  /// [timestamp] is when this entry was created/updated.
  /// [ttl] is the optional time-to-live duration. If null, the entry never expires.
  CacheEntry({
    required Map<String, dynamic> data,
    required this.timestamp,
    this.ttl,
  }) : data = _deepConvertMap(data);

  // For data that is already a copy.
  CacheEntry._(this.data, this.timestamp, this.ttl);

  /// Creates a cache entry from a JSON map.
  ///
  /// Useful for deserializing from persistent storage.
  factory CacheEntry.fromJson(Map<String, dynamic> json) => CacheEntry._(
    _deepConvertMap(json['data'] as Map),
    DateTime.parse(json['timestamp'] as String),
    json['ttl'] != null ? Duration(milliseconds: json['ttl'] as int) : null,
  );

  /// Recursively converts Map<dynamic, dynamic> to Map<String, dynamic>
  static Map<String, dynamic> _deepConvertMap(Map<dynamic, dynamic> map) {
    final result = <String, dynamic>{};
    map.forEach((key, value) {
      result[key.toString()] = _deepConvertValue(value);
    });
    return result;
  }

  /// Recursively converts values, handling nested maps and lists
  static dynamic _deepConvertValue(dynamic value) {
    if (value is Map) {
      return _deepConvertMap(value);
    } else if (value is List) {
      return value.map(_deepConvertValue).toList();
    }
    return value;
  }

  /// The cached response data.
  final Map<String, dynamic> data;

  /// When this entry was created or last updated.
  final DateTime timestamp;

  /// Time-to-live duration. If null, the entry never expires.
  final Duration? ttl;

  /// Checks if this cache entry has expired based on its TTL.
  ///
  /// Returns `false` if no TTL is set (never expires).
  /// Returns `true` if the current time exceeds timestamp + TTL.
  bool get isExpired {
    if (ttl == null) return false;
    return DateTime.now().difference(timestamp) > ttl!;
  }

  /// Converts this cache entry to a JSON-serializable map.
  ///
  /// Useful for persistent storage implementations like Hive or SharedPreferences.
  Map<String, dynamic> toJson() => {
    'data': data,
    'timestamp': timestamp.toIso8601String(),
    'ttl': ttl?.inMilliseconds,
  };

  @override
  String toString() =>
      'CacheEntry('
      'timestamp: $timestamp, '
      'ttl: $ttl, '
      'expired: $isExpired, '
      'dataKeys: ${data.keys.join(", ")}'
      ')';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CacheEntry &&
          runtimeType == other.runtimeType &&
          const DeepCollectionEquality().equals(data, other.data) &&
          timestamp == other.timestamp &&
          ttl == other.ttl;

  @override
  int get hashCode =>
      Object.hash(const DeepCollectionEquality().hash(data), timestamp, ttl);
}
