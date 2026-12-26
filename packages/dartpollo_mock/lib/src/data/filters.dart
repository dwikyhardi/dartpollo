import 'dart:convert';

import '../engine/execute.dart' show FieldFailure;
import '../engine/schema.dart';
import 'model.dart';
import 'objects.dart';
import 'samples.dart';

/// Arguments that hold other arguments, such as `input` and `pagination`,
/// with all values on one level. The outer value wins when names repeat.
Map<String, Object?> flatten(Map<String, Object?> args) {
  final flat = <String, Object?>{};
  var level = [args];
  while (level.isNotEmpty) {
    final next = <Map<String, Object?>>[];
    for (final map in level) {
      for (final MapEntry(:key, :value) in map.entries) {
        if (value is Map<String, Object?>) {
          next.add(value);
        } else {
          flat.putIfAbsent(key, () => value);
        }
      }
    }
    level = next;
  }
  return flat;
}

/// The part of a list that the paging arguments ask for.
class Slice {
  Slice._(this.items, this.start, this.total, this.size, this._idOf);

  /// [paging] holds arguments from [Filter.pagingOf].
  /// [idOf] gives the ID of an item, or null for an item without one.
  factory Slice.of(
    List<Object?> all,
    Map<String, Object?> paging, {
    required String? Function(Object? item) idOf,
    required int? defaultSize,
    required int maxSize,
  }) {
    int? number(Set<String> names) {
      for (final name in names) {
        final value = paging[name];
        if (value is! int) continue;
        if (value < 0) throw FieldFailure('"$name" must not be negative.');
        return value;
      }
      return null;
    }

    int? atMost(int? size) => size == null || size < maxSize ? size : maxSize;

    final size = atMost(number(sizeNames));
    final last = atMost(number(const {'last'}));
    var start = 0;
    var end = all.length;
    for (final name in afterNames) {
      if (paging[name] case final String cursor) {
        final (index, isThere) = _find(cursor, all, idOf);
        start = isThere ? index + 1 : index;
      }
    }
    for (final name in beforeNames) {
      if (paging[name] case final String cursor) {
        end = _find(cursor, all, idOf).$1;
      }
    }
    final page = number(pageNames);
    final pageSize = atMost(defaultSize ?? (page == null ? null : 20));
    final limit = size ?? (last == null ? pageSize : null);
    final skip =
        number(skipNames) ??
        (page != null && page > 1 ? (page - 1) * (limit ?? pageSize!) : 0);
    start = (start + skip).clamp(0, all.length);
    if (end < start) end = start;
    if (limit != null && end - start > limit) end = start + limit;
    if (last != null && end - start > last) start = end - last;
    if (end - start > maxSize) end = start + maxSize;
    return Slice._(
      all.sublist(start, end),
      start,
      all.length,
      limit ?? last ?? all.length,
      idOf,
    );
  }

  /// The position of the item that [cursor] was made for, and whether the item
  /// is still there. If it was deleted, the next one now has its position.
  static (int, bool) _find(
    String cursor,
    List<Object?> all,
    String? Function(Object? item) idOf,
  ) {
    try {
      final text = utf8.decode(base64.decode(cursor));
      final colon = text.indexOf(':');
      final position = int.tryParse(
        colon < 0 ? text : text.substring(0, colon),
      );
      if (position != null && position >= 0) {
        if (colon >= 0) {
          final id = text.substring(colon + 1);
          final index = all.indexWhere((item) => idOf(item) == id);
          if (index >= 0) return (index, true);
        }
        return (position.clamp(0, all.length), colon < 0);
      }
    } on FormatException {
      // Reported below.
    }
    throw FieldFailure('"$cursor" is not a cursor of this list.');
  }

  /// A cursor for the item at [index] with this [id].
  static String cursor(int index, String? id) =>
      base64.encode(utf8.encode(id == null ? '$index' : '$index:$id'));

  final List<Object?> items;
  final int start;
  final int total;
  final int size;
  final String? Function(Object? item) _idOf;

  int get end => start + items.length;

  /// The cursor of item number [index] of this page.
  String cursorOf(int index) => cursor(start + index, _idOf(items[index]));

  /// The value of a page field such as `totalCount`, if [name] is one.
  (bool, Object?) valueOf(String name) {
    final first = items.isEmpty ? null : cursorOf(0);
    final last = items.isEmpty ? null : cursorOf(items.length - 1);
    final pages = size < 1 ? 0 : (total / size).ceil();
    final page = size < 1 ? 1 : start ~/ size + 1;
    return switch (plainName(name)) {
      'total' ||
      'totalcount' ||
      'totalitems' ||
      'totalresults' ||
      'totalelements' ||
      'count' => (true, total),
      'totalpages' || 'pagecount' || 'pages' || 'lastpage' => (true, pages),
      'page' || 'currentpage' || 'pagenumber' => (true, page),
      'pagesize' ||
      'perpage' ||
      'limit' ||
      'itemsperpage' ||
      'size' => (true, size),
      'offset' || 'skip' => (true, start),
      'hasnextpage' || 'hasnext' || 'hasmore' || 'hasmorepages' => (
        true,
        end < total,
      ),
      'haspreviouspage' || 'hasprevious' || 'hasprev' || 'hasprevpage' => (
        true,
        start > 0,
      ),
      'startcursor' || 'previouscursor' || 'prevcursor' => (
        true,
        first,
      ),
      'endcursor' => (true, last),
      'nextcursor' || 'cursor' => (
        true,
        end < total ? last : null,
      ),
      'nextpage' => (true, end < total ? page + 1 : null),
      'previouspage' || 'prevpage' => (true, page > 1 ? page - 1 : null),
      'nextoffset' => (true, end < total ? end : null),
      _ => (false, null),
    };
  }
}

/// Whether [name] says something about a page, such as `hasNextPage`.
bool isPageValue(String name) => const {
  'total', 'totalcount', 'totalitems', 'totalresults', 'totalpages', //
  'hasnextpage', 'hasnext', 'hasmore', 'endcursor', 'nextcursor',
  'currentpage', 'pagecount', 'perpage', 'pagesize', 'nextpage',
}.contains(plainName(name));

/// Compares objects with arguments such as `status` or `filter`.
class Filter {
  Filter(this.objects, this.element);

  static const _searchNames = {
    'search', 'searchterm', 'searchtext', 'searchquery', 'q', 'query', //
    'text', 'term', 'keyword', 'keywords',
  };

  static const _filterWords = {
    'filter', 'filters', 'where', 'condition', 'conditions', 'criteria', //
    'and', 'or', 'not',
  };

  static bool _isFilterName(String name) =>
      splitName(name).any(_filterWords.contains);

  static const _pagingWords = {
    'page', 'paging', 'pagination', 'paginate', 'pageable', 'pager', 'paged', //
  };
  static const _pagingObjects = {'options', 'cursor', 'slice', 'window'};

  /// Whether [value] pages the list, also inside a filter. [name] can be a
  /// field too, such as `landingPage`: then [value] must not name its fields.
  bool _isPagingObject(
    SchemaType type,
    String name,
    Map<String, Object?> value,
  ) {
    if (!splitName(name).any(_pagingWords.contains) &&
        !_pagingObjects.contains(plainName(name))) {
      return false;
    }
    if (!value.keys.any(isPagingName)) return false;
    final field = _fieldOf(type, name);
    if (field == null) return true;
    final target = objects.schema.types[field.type.named]!;
    return !value.keys.any((key) => _fieldOf(target, key) != null);
  }

  final Objects objects;
  final SchemaType element;

  Object? _read(MockObject item, FieldDef field) => objects.read(item, field);

  /// The paging arguments in [args], also from objects such as `pagination`.
  ///
  /// In a filter the same names can compare a field, as in
  /// `{createdAt: {after: "2025-06-01"}}`. Those are left out.
  Map<String, Object?> pagingOf(Map<String, Object?> args) {
    final paging = <String, Object?>{};
    void read(Map<String, Object?> args, SchemaType type, bool inFilter) {
      final inner = <void Function()>[];
      for (final MapEntry(key: name, :value) in args.entries) {
        final field = _fieldOf(type, name);
        if (value is Map<String, Object?>) {
          if (_isPagingObject(type, name, value)) {
            inner.add(() => read(value, element, false));
            continue;
          }
          final target = field == null
              ? type
              : objects.schema.types[field.type.named]!;
          final isFilter = _isFilterName(name);
          if (target.isLeaf || inFilter && field == null && !isFilter) continue;
          inner.add(
            () => read(value, target, inFilter || field != null || isFilter),
          );
        } else if (isPagingName(name) &&
            // Some clients send an empty cursor for the first page.
            value != null &&
            value != '' &&
            !(inFilter && (field != null || value is! int))) {
          paging.putIfAbsent(plainName(name), () => value);
        }
      }
      // The outer value wins when names repeat.
      for (final next in inner) {
        next();
      }
    }

    read(args, element, false);
    return paging;
  }

  FieldDef? _fieldOf(SchemaType type, String name) {
    for (final member in objects.schema.possibleTypes(type)) {
      if (member.fields[name] case final field?) return field;
    }
    return null;
  }

  /// Whether [item] fits all [args] that say something about its fields.
  /// Arguments that are not understood do not remove anything.
  ///
  /// [inFilter] says that [args] are the content of a filter, where a name such
  /// as `count` is a field and not the size of a page.
  bool matches(
    MockObject item,
    Map<String, Object?> args, {
    bool inFilter = false,
  }) {
    for (final MapEntry(key: name, :value) in args.entries) {
      if (value == null) continue;
      final plain = plainName(name);
      switch (value) {
        case final List<Object?> options when plain == 'or':
          final maps = options.whereType<Map<String, Object?>>();
          if (maps.isNotEmpty &&
              !maps.any((m) => matches(item, m, inFilter: true))) {
            return false;
          }
          continue;
        case final List<Object?> all when plain == 'and':
          if (!all.whereType<Map<String, Object?>>().every(
            (m) => matches(item, m, inFilter: true),
          )) {
            return false;
          }
          continue;
        case final Map<String, Object?> other when plain == 'not':
          if (matches(item, other, inFilter: true)) return false;
          continue;
        default:
      }
      final field = item.type.fields[name];
      if (field != null &&
          (inFilter || !(isPagingName(name) && value is int))) {
        if (!_fieldMatches(item, field, value)) return false;
        continue;
      }
      if (isPagingName(name)) continue;
      if (_searchNames.contains(plain) && value is String) {
        // A union has its own search language, so its words are ignored.
        if (!element.isAbstract && !_contains(item, value)) return false;
      } else if (_related(item, name) case final id?) {
        final wanted = value is List ? value : [value];
        if (!wanted.any((w) => '$w' == id)) return false;
      } else if (_plural(item, name) case final field? when value is List) {
        if (!_fieldMatches(item, field, value)) return false;
      } else if (value is Map<String, Object?>) {
        final isFilter =
            (inFilter || _isFilterName(name)) &&
            !_isPagingObject(item.type, name, value);
        if (!matches(item, value, inFilter: isFilter)) return false;
      }
    }
    return true;
  }

  /// `authorId` compares with the ID of `author`.
  String? _related(MockObject item, String name) {
    for (final ending in const ['Id', '_id', 'ID', 'Ids', '_ids', 'IDs']) {
      if (!name.endsWith(ending) || name.length == ending.length) continue;
      final field =
          item.type.fields[name.substring(0, name.length - ending.length)];
      if (field == null || objects.model.shapeOf(field) != null) return null;
      final value = _read(item, field);
      return value is MockObject ? value.id : null;
    }
    return null;
  }

  /// `statuses` and `statusIn` compare with `status`.
  FieldDef? _plural(MockObject item, String name) {
    for (final one in singulars(name)) {
      if (item.type.fields[one] case final field?) return field;
    }
    return name.endsWith('In')
        ? item.type.fields[name.substring(0, name.length - 2)]
        : null;
  }

  bool _fieldMatches(MockObject item, FieldDef field, Object value) {
    final actual = _read(item, field);
    if (actual is MockObject && value is Map<String, Object?>) {
      return matches(actual, value, inFilter: true);
    }
    if (actual is MockPage) return true;
    if (value is Map<String, Object?>) {
      return value.entries.every((e) => _compare(actual, e.key, e.value));
    }
    if (value is List) return _compare(actual, 'in', value);
    return _same(actual, value);
  }

  static bool _same(Object? actual, Object? value) => actual is List
      ? actual.any((a) => _same(a, value))
      : actual is MockObject
      ? actual.id == '$value'
      : actual is num && value is num
      ? actual == value
      : '$actual' == '$value';

  static int? _order(Object? a, Object? b) => switch ((a, b)) {
    (final num a, final num b) => a.compareTo(b),
    (final String a, final String b) => a.compareTo(b),
    _ => null,
  };

  static bool _compare(Object? actual, String operator, Object? value) {
    if (value == null) return true;
    final order = _order(actual, value);
    String text() => '$actual'.toLowerCase();
    String part() => '$value'.toLowerCase().replaceAll('%', '');
    return switch (plainName(operator)) {
      'eq' || 'equals' || 'equal' || 'is' || 'equalto' => _same(actual, value),
      'ne' ||
      'neq' ||
      'not' ||
      'isnot' ||
      'notequals' ||
      'notequalto' => !_same(actual, value),
      'in' ||
      'oneof' ||
      'isin' => value is! List || value.any((v) => _same(actual, v)),
      'nin' || 'notin' => value is! List || !value.any((v) => _same(actual, v)),
      'gt' || 'greaterthan' || 'after' => order == null || order > 0,
      'gte' || 'greaterthanorequal' => order == null || order >= 0,
      'lt' || 'lessthan' || 'before' => order == null || order < 0,
      'lte' || 'lessthanorequal' => order == null || order <= 0,
      'contains' ||
      'like' ||
      'ilike' ||
      'includes' ||
      'matches' => text().contains(part()),
      'startswith' => text().startsWith(part()),
      'endswith' => text().endsWith(part()),
      _ => true,
    };
  }

  bool _contains(MockObject item, String words) {
    final wanted = words.trim().toLowerCase();
    if (wanted.isEmpty) return true;
    final texts = item.type.fields.values
        .where((f) => f.type.named == 'String' && f.args.isEmpty)
        .take(12);
    return texts.any(
      (f) => '${_read(item, f)}'.toLowerCase().contains(wanted),
    );
  }
}
