import '../engine/schema.dart';
import '../settings.dart';
import 'hash.dart';
import 'samples.dart';
import 'value.dart';

/// How a field returns several objects.
enum ListKind {
  /// `[User]`
  plain,

  /// A Relay connection with `edges` or `nodes`.
  connection,

  /// An object with one list and numbers such as `total`.
  page,
}

typedef ListShape = ({ListKind kind, SchemaType element});

/// What names and types in a schema say about its data. Does not change while
/// the server runs.
class Model {
  Model(this.schema, this.settings) {
    for (final type in schema.types.values) {
      _byName.putIfAbsent(splitName(type.name).join(), () => type);
    }
  }

  static const _listNames = {
    'items', 'data', 'results', 'records', 'nodes', 'content', 'rows', //
    'list', 'entries', 'values', 'docs', 'hits', 'objects', 'elements',
  };
  static const _pageWords = {
    'page', 'paginated', 'paged', 'paginator', 'list', 'result', 'results', //
    'response', 'collection', 'connection', 'set',
  };
  static const _parentWords = {
    'parent', 'reply', 'replied', 'manager', 'supervisor', 'reports', //
  };

  final Schema schema;
  final MockSettings settings;
  final Map<String, SchemaType> _byName = {};
  final Map<String, FieldDef?> _keys = {};
  final Map<String, List<String>> _ids = {};
  final Map<String, Map<String, int>> _positions = {};
  final Map<String, Map<String, Map<String, Object?>>> _records = {};
  final Map<String, int> _counts = {};
  final Map<FieldDef, ListShape?> _shapes = Map.identity();
  final Map<FieldDef, FieldDef?> _inverses = Map.identity();

  /// The type with this name, written in any style.
  SchemaType? typeNamed(Iterable<String> words) {
    final name = words.join();
    if (_byName[name] case final type?) return type;
    for (final one in singulars(name)) {
      if (_byName[one] case final type?) return type;
    }
    return null;
  }

  /// The field that identifies objects of [type], or null.
  FieldDef? keyOf(SchemaType type) => _keys.putIfAbsent(type.name, () {
    if (type.kind != TypeKind.object || schema.isRoot(type.name)) return null;
    final configured = settings.types[type.name]?.key;
    if (configured != null) return type.fields[configured];
    for (final name in const ['id', '_id', 'uuid', 'ID', 'guid']) {
      final field = type.fields[name];
      if (field != null && !field.type.isList && _isLeaf(field)) return field;
    }
    final ids = type.fields.values.where(
      (f) => f.type is NonNullRef && f.type.named == 'ID' && !f.type.isList,
    );
    return ids.length == 1 ? ids.single : null;
  });

  bool _isLeaf(FieldDef field) =>
      schema.types[field.type.named]?.isLeaf ?? false;

  /// Whether objects of [type] can be found again by their ID.
  bool isEntity(SchemaType type) => keyOf(type) != null;

  /// The object types to use for [type].
  List<SchemaType> membersOf(SchemaType type) {
    final chosen = settings.types[type.name]?.members ?? const [];
    final possible = schema.possibleTypes(type);
    if (chosen.isEmpty) return possible;
    return [
      for (final name in chosen)
        if (schema.isPossible(type, name)) schema.types[name]!,
    ];
  }

  /// The configured value of a field, from its type or an interface.
  (bool, Object?) fixed(SchemaType type, String field) {
    for (final name in [type.name, ...type.interfaces]) {
      final fields = settings.types[name]?.fields;
      if (fields != null && fields.containsKey(field)) {
        return (true, fields[field]);
      }
    }
    return (false, null);
  }

  // --- Objects and IDs -------------------------------------------------------

  /// How many objects of [type] are generated.
  ///
  /// A type that belongs to another one gets more: 10 users, 50 posts, 250
  /// comments.
  int countOf(SchemaType type) => _counts.putIfAbsent(type.name, () {
    final records = settings.types[type.name]?.records.length ?? 0;
    final configured = settings.types[type.name]?.count;
    if (configured != null) return configured < records ? records : configured;
    final depth = _depth(type, {});
    final count = switch (depth) {
      0 => 10,
      1 => 50,
      _ => 250,
    };
    return count < records ? records : count;
  });

  int _depth(SchemaType type, Set<String> seen) {
    if (!seen.add(type.name)) return 0;
    var depth = 0;
    for (final field in type.fields.values) {
      final parent = schema.types[field.type.named]!;
      if (field.type.isList ||
          parent.name == type.name ||
          !isInverse(type, field)) {
        continue;
      }
      final above = 1 + _depth(parent, seen);
      if (above > depth) depth = above;
      if (depth > 1) break;
    }
    seen.remove(type.name);
    return depth;
  }

  /// The IDs of the generated objects of [type].
  List<String> idsOf(SchemaType type) => _ids.putIfAbsent(type.name, () {
    final key = keyOf(type);
    if (key == null) return const [];
    final records = settings.types[type.name]?.records ?? const [];
    final byId = _records.putIfAbsent(type.name, () => {});
    final ids = <String>{};
    for (var index = 1; index <= countOf(type); index++) {
      final record = index <= records.length ? records[index - 1] : null;
      final given = record?[key.name];
      var id = given == null ? newId(type, index) : '$given';
      while (!ids.add(id)) {
        final number = int.tryParse(id);
        id = number == null ? '$id-$index' : '${number + countOf(type)}';
      }
      if (record != null) byId[id] = record;
    }
    return List.unmodifiable(ids);
  });

  /// Fixed values for one object.
  Map<String, Object?> recordOf(SchemaType type, String id) {
    if (settings.types[type.name]?.records.isEmpty ?? true) return const {};
    idsOf(type);
    return _records[type.name]?[id] ?? const {};
  }

  /// The position of [id] in its collection, from 1.
  int positionOf(SchemaType type, String id) =>
      _positions.putIfAbsent(
        type.name,
        () => {for (final (i, id) in idsOf(type).indexed) id: i + 1},
      )[id] ??
      1 + mixText(settings.seed, id) % 100000;

  /// The ID of object number [index] of [type].
  String newId(SchemaType type, int index) {
    final key = keyOf(type)!;
    final name = key.type.named;
    final (isFixed, rule) = fixed(type, key.name);
    final seed = mix(mixText(settings.seed, type.name), index);
    final sample = Sample(
      seed: seed,
      index: index,
      typeName: type.name,
      now: settings.today,
      valueSeed: mixText(seed, key.name),
    );
    if (isFixed) return '${evaluate(rule, sample, key.name) ?? '$type-$index'}';
    if (name == 'Int' || name == 'Float') return '$index';
    if (settings.scalars[name] case final rule?) {
      return '${evaluate(rule, sample, key.name)}';
    }
    final normal = splitName(key.name).last;
    final isPlain =
        name == 'ID' || const {'id', 'uuid', 'guid'}.contains(normal);
    if (name == 'ID' || name == 'String') {
      if (splitName(key.name).last == 'uuid') {
        return '${kinds['uuid']!(sample)}';
      }
      if (isPlain) return '$type-$index';
      return '${builtInSample(name, key.name, sample)}';
    }
    return '${customSample(name, key.name, sample) ?? '$type-$index'}';
  }

  /// Runs a rule for [field] that does not need an object. Custom functions get
  /// the number of the object as its ID.
  static Object? evaluate(Object? rule, Sample sample, String field) =>
      switch (rule) {
        OneOfValue(:final options) => sample.draw.pick(options),
        BetweenValue() => rule.from(sample.draw),
        PatternValue() => rule.from(sample.draw),
        LikeValue(:final kind) => kinds[kind]!(sample),
        CustomValue(:final create) => create(
          MockField(
            typeName: sample.typeName,
            fieldName: field,
            id: '${sample.index}',
            args: const {},
            draw: sample.draw,
          ),
        ),
        _ => rule,
      };

  /// Finds the type of an object from its ID alone.
  SchemaType? typeOfId(SchemaType type, String id) {
    if (!type.isAbstract) return type;
    final dash = id.indexOf('-');
    if (dash > 0) {
      final named = schema.types[id.substring(0, dash)];
      if (named != null && schema.isPossible(type, named.name)) return named;
    }
    for (final member in membersOf(type)) {
      if (idsOf(member).contains(id)) return member;
    }
    return null;
  }

  // --- Relations -------------------------------------------------------------

  /// The list that [field] returns, or null when it returns one value.
  ListShape? shapeOf(FieldDef field) => _shapes.putIfAbsent(field, () {
    final type = schema.types[field.type.named]!;
    if (field.type.isList) return (kind: ListKind.plain, element: type);
    if (type.kind != TypeKind.object) return null;
    final edges = type.fields['edges'];
    if (edges != null && edges.type.isList) {
      final node = schema.types[edges.type.named]!.fields['node'];
      if (node != null) {
        return (
          kind: ListKind.connection,
          element: schema.types[node.type.named]!,
        );
      }
    }
    if (isEntity(type)) return null;
    final lists = [
      for (final f in type.fields.values)
        if (f.type.isList && schema.types[f.type.named]!.isComposite) f,
    ];
    if (lists.length != 1) return null;
    final list = lists.single;
    final element = schema.types[list.type.named]!;
    final named =
        _listNames.contains(list.name) ||
        typeNamed(splitName(list.name)) == element;
    final paged =
        splitName(type.name).any(_pageWords.contains) ||
        field.args.keys.any(isPagingName) ||
        type.fields.keys.any(isTotalName);
    return named && paged ? (kind: ListKind.page, element: element) : null;
  });

  /// The field of the child type that points back to [parent], for a [list]
  /// such as `User.posts`. Both sides then always agree.
  FieldDef? inverseOf(SchemaType parent, FieldDef list) {
    return _inverses.putIfAbsent(list, () {
      if (!isEntity(parent)) return null;
      final child = shapeOf(list)?.element;
      if (child == null || !isEntity(child)) return null;
      final isSelf = child.name == parent.name;
      final back = [
        for (final field in child.fields.values)
          if (field.type.named == parent.name &&
              !field.type.isList &&
              (!isSelf || splitName(field.name).any(_parentWords.contains)))
            field,
      ];
      if (back.isEmpty) return null;
      final lists = parent.fields.values.where(
        (f) => shapeOf(f)?.element.name == child.name,
      );
      if (lists.length > 1 && typeNamed(splitName(list.name)) != child) {
        return null;
      }
      return back.first;
    });
  }

  /// Whether [field] of [child] is the other side of a list of its parent.
  bool isInverse(SchemaType child, FieldDef field) {
    final parent = schema.types[field.type.named]!;
    return parent.kind == TypeKind.object &&
        parent.fields.values.any((f) => inverseOf(parent, f) == field);
  }
}

/// `categories` becomes `category`, and `posts` becomes `post`.
String singular(String word) {
  if (word.endsWith('ies') && word.length > 4) {
    return '${word.substring(0, word.length - 3)}y';
  }
  for (final ending in const ['sses', 'shes', 'ches', 'xes', 'zes']) {
    if (word.endsWith(ending)) return word.substring(0, word.length - 2);
  }
  return word.endsWith('s') && !word.endsWith('ss')
      ? word.substring(0, word.length - 1)
      : word;
}

/// What [word] can be the plural of, the most likely first. The ending does not
/// tell: `statuses` is `status`, but `houses` is `house`.
List<String> singulars(String word) => [
  singular(word),
  if (word.endsWith('s') && !word.endsWith('ss')) ...[
    word.substring(0, word.length - 1),
    if (word.endsWith('es')) word.substring(0, word.length - 2),
  ],
];

String plainName(String name) => name.replaceAll('_', '').toLowerCase();

const Set<String> sizeNames = {
  'first', 'limit', 'take', 'size', 'pagesize', 'perpage', 'count', 'max', //
  'top', 'maxresults', 'pagelimit', 'itemsperpage',
};
const Set<String> skipNames = {'skip', 'offset', 'startindex'};
const Set<String> pageNames = {'page', 'pagenumber', 'currentpage', 'pageno'};
const Set<String> afterNames = {
  'after', 'cursor', 'aftercursor', 'nextcursor', 'pagetoken', 'startafter', //
};
const Set<String> beforeNames = {'before', 'beforecursor'};

bool isPagingName(String name) {
  final plain = plainName(name);
  return sizeNames.contains(plain) ||
      skipNames.contains(plain) ||
      pageNames.contains(plain) ||
      afterNames.contains(plain) ||
      beforeNames.contains(plain) ||
      plain == 'last';
}

bool isTotalName(String name) => const {
  'total', 'totalcount', 'totalitems', 'totalresults', 'totalpages', //
  'hasmore', 'hasnext', 'hasnextpage', 'nextcursor', 'pageinfo',
}.contains(plainName(name));
