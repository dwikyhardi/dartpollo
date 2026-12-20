import 'dart:convert';

import '../engine/execute.dart' show FieldFailure;
import '../settings.dart';

/// Points to an object by type and ID.
class Ref {
  const Ref(this.type, this.id);

  final String type;
  final String id;

  Map<String, Object?> toJson() => {r'$ref': type, 'id': id};

  @override
  bool operator ==(Object other) =>
      other is Ref && other.type == type && other.id == id;

  @override
  int get hashCode => Object.hash(type, id);

  @override
  String toString() => '$type $id';
}

/// Reads the [Ref]s that [Ref.toJson] wrote.
Object? restoreRefs(Object? json) => switch (json) {
  {r'$ref': final String type, 'id': final String id} => Ref(type, id),
  final Map<String, Object?> map => {
    for (final MapEntry(:key, :value) in map.entries) key: restoreRefs(value),
  },
  final List<Object?> list => [...list.map(restoreRefs)],
  _ => json,
};

/// The changes that were made to the generated data.
///
/// Only differences are kept, so an untouched server stores nothing.
class MockStore {
  MockStore([this.limits = const MockLimits()]);

  final MockLimits limits;

  /// Called after every change.
  void Function()? onChange;

  final Map<String, Map<String, Map<String, Object?>>> _values = {};
  final Map<String, List<String>> _created = {};
  final Map<String, Set<String>> _deleted = {};
  final Map<Ref, int> _sizes = {};
  int _bytes = 0;

  /// Counts up with every change and gives new objects their number.
  int get changes => _changes;
  int _changes = 0;

  bool get isEmpty => _sizes.isEmpty;

  /// The IDs of created objects, newest first.
  List<String> createdOf(String type) => _created[type] ?? const [];

  bool isCreated(String type, String id) =>
      _created[type]?.contains(id) ?? false;

  bool isDeleted(String type, String id) =>
      _deleted[type]?.contains(id) ?? false;

  List<String> deletedOf(String type) => [...?_deleted[type]];

  Map<String, Object?> valuesOf(String type, String id) =>
      _values[type]?[id] ?? const {};

  /// Every change by type and ID.
  Iterable<Ref> get changed => _sizes.keys;

  /// Adds [values] to the ones already stored for the object. Returns the size
  /// of what is stored for it now.
  int put(
    String type,
    String id,
    Map<String, Object?> values, {
    bool create = false,
  }) {
    final merged = create ? {...values} : {...valuesOf(type, id), ...values};
    final size = utf8.encode(jsonEncode(merged)).length;
    _keep(Ref(type, id), size);
    _values.putIfAbsent(type, () => {})[id] = merged;
    _deleted[type]?.remove(id);
    if (create) {
      _created.putIfAbsent(type, () => [])
        ..remove(id)
        ..insert(0, id);
    }
    _notify();
    return size;
  }

  void delete(String type, String id) {
    _keep(Ref(type, id), 0);
    _values[type]?.remove(id);
    _created[type]?.remove(id);
    _deleted.putIfAbsent(type, () => {}).add(id);
    _notify();
  }

  /// Forgets the changes of one object, which brings back its generated data.
  void forget(String type, String id) {
    _bytes -= _sizes.remove(Ref(type, id)) ?? 0;
    _values[type]?.remove(id);
    _created[type]?.remove(id);
    _deleted[type]?.remove(id);
    _notify();
  }

  /// Forgets every change.
  void clear() {
    _values.clear();
    _created.clear();
    _deleted.clear();
    _sizes.clear();
    _bytes = 0;
    _changes = 0;
    onChange?.call();
  }

  void _notify() {
    _changes++;
    onChange?.call();
  }

  /// Refuses a change that does not fit before anything is changed.
  void _keep(Ref ref, int size) {
    final total = ref.type.length + ref.id.length + size;
    final bytes = _bytes - (_sizes[ref] ?? 0) + total;
    if (!_sizes.containsKey(ref) && _sizes.length >= limits.storedObjects) {
      throw FieldFailure(
        'The mock server already remembers ${limits.storedObjects} changed '
        'objects, its limit. Reset the data to continue.',
      );
    }
    if (bytes > limits.storedBytes) {
      throw FieldFailure(
        'The mock server remembers at most ${limits.storedBytes} bytes of '
        'changes. Reset the data to continue.',
      );
    }
    _sizes[ref] = total;
    _bytes = bytes;
  }

  Map<String, Object?> toJson() => {
    'changes': _changes,
    'values': _values,
    'created': _created,
    'deleted': {
      for (final MapEntry(:key, :value) in _deleted.entries)
        if (value.isNotEmpty) key: [...value],
    },
  };

  /// Replaces the changes with the ones in [json]. Objects of types that are
  /// not in [types] are left out, because the schema may have changed.
  void load(Object? json, Set<String> types) {
    clear();
    if (json is! Map<String, Object?>) {
      throw const FormatException('Expected a JSON object.');
    }
    final values = json['values'];
    final created = json['created'];
    final deleted = json['deleted'];
    final changes = json['changes'];
    if (values is! Map<String, Object?> ||
        created is! Map<String, Object?> ||
        deleted is! Map<String, Object?> ||
        changes is! int) {
      throw const FormatException('This is not a dartpollo_mock data file.');
    }
    for (final MapEntry(key: type, value: ids) in created.entries) {
      if (!types.contains(type)) continue;
      for (final id in (ids! as List).cast<String>().reversed) {
        put(type, id, const {}, create: true);
      }
    }
    for (final MapEntry(key: type, value: objects) in values.entries) {
      if (!types.contains(type)) continue;
      for (final MapEntry(key: id, :value)
          in (objects! as Map<String, Object?>).entries) {
        put(type, id, restoreRefs(value)! as Map<String, Object?>);
      }
    }
    for (final MapEntry(key: type, value: ids) in deleted.entries) {
      if (!types.contains(type)) continue;
      for (final id in (ids! as List).cast<String>()) {
        delete(type, id);
      }
    }
    _changes = changes;
  }
}
