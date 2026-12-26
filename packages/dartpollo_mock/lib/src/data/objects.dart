import '../engine/execute.dart';
import '../engine/schema.dart';
import '../settings.dart';
import 'filters.dart';
import 'hash.dart';
import 'model.dart';
import 'samples.dart';
import 'store.dart';
import 'value.dart';

/// One object of the fake API.
class MockObject {
  MockObject(
    this.type,
    this.id, {
    required this.index,
    this.fixed = const {},
    this.byResponse = false,
  });

  final SchemaType type;

  /// The ID, or the place where the object was found if it has none.
  final String id;

  /// The position in its collection, from 1.
  final int index;

  /// Values that go before all others.
  final Map<String, Object?> fixed;

  /// Whether [fixed] uses the names of the response instead of field names.
  final bool byResponse;

  @override
  String toString() => '$type $id';
}

/// A connection or another object around one page of a list.
class MockPage {
  MockPage(this.type, this.shape, this.slice, this.base);

  final SchemaType type;
  final ListShape shape;
  final Slice slice;

  /// Gives the fields that are not about the list.
  final MockObject base;
}

/// A Relay edge.
class MockEdge {
  MockEdge(this.type, this.node, this.cursor, this.base);

  final SchemaType type;
  final Object? node;
  final String cursor;
  final MockObject base;
}

/// What a mutation returns around the changed object.
class MockPayload {
  MockPayload(this.type, this.object, this.base, this.args);

  final SchemaType type;

  /// The object that was changed, or the one that was deleted.
  final MockObject object;
  final MockObject base;
  final Map<String, Object?> args;
}

/// Reads the generated data together with the changes in [store].
class Objects {
  Objects(this.model, this.store);

  static const _maxMembers = 20;
  static const _connectionSize = 20;
  static final _query = RegExp(r'^(?:[^%]|%[0-9A-Fa-f]{2})*$');

  final Model model;
  final MockStore store;

  Schema get schema => model.schema;
  MockSettings get settings => model.settings;

  // --- Finding objects -------------------------------------------------------

  MockObject object(
    SchemaType type,
    String id, {
    Map<String, Object?> fixed = const {},
    bool byResponse = false,
  }) => MockObject(
    type,
    id,
    index: model.positionOf(type, id),
    fixed: fixed,
    byResponse: byResponse,
  );

  /// The query or mutation type itself.
  MockObject rootOf(SchemaType type, {Map<String, Object?> fixed = const {}}) =>
      MockObject(
        type,
        type.name,
        index: 1,
        fixed: fixed,
        byResponse: fixed.isNotEmpty,
      );

  /// All objects of [type] that were not deleted, new ones first.
  List<MockObject> all(SchemaType type) => [
    for (final id in store.createdOf(type.name)) object(type, id),
    for (final id in model.idsOf(type))
      if (!store.isDeleted(type.name, id) && !store.isCreated(type.name, id))
        object(type, id),
  ];

  /// How many objects [all] returns, without making them.
  int countAll(SchemaType type) {
    final base = model.idsOf(type).toSet();
    return base.length -
        store.deletedOf(type.name).where(base.contains).length +
        store.createdOf(type.name).where((id) => !base.contains(id)).length;
  }

  /// The object with [id], or null if it was deleted.
  ///
  /// Any other ID works, also one that no list returns.
  MockObject? find(SchemaType type, String id) {
    final concrete = model.typeOfId(type, id) ?? _createdType(type, id);
    if (concrete == null || store.isDeleted(concrete.name, id)) return null;
    return object(concrete, id);
  }

  SchemaType? _createdType(SchemaType type, String id) => model
      .membersOf(type)
      .where((t) => store.isCreated(t.name, id))
      .firstOrNull;

  // --- Values ----------------------------------------------------------------

  Object? resolve(FieldCall call) => read(
    call.source,
    call.field,
    args: call.args,
    responseKey: call.responseKey,
  );

  String? typeOf(Object? value) => switch (value) {
    MockObject(:final type) ||
    MockPage(:final type) ||
    MockEdge(:final type) ||
    MockPayload(:final type) => type.name,
    _ => null,
  };

  /// The value of [field] for [source], which this class returned earlier.
  Object? read(
    Object? source,
    FieldDef field, {
    Map<String, Object?> args = const {},
    String? responseKey,
  }) => switch (source) {
    MockObject() => _objectField(source, field, args, responseKey),
    MockPage() => _pageField(source, field, args, responseKey),
    MockEdge() => switch (field.name) {
      'node' => source.node,
      'cursor' => source.cursor,
      _ => _objectField(source.base, field, args, responseKey),
    },
    MockPayload() => _payloadField(source, field, args, responseKey),
    _ => null,
  };

  Object? _objectField(
    MockObject parent,
    FieldDef field,
    Map<String, Object?> args,
    String? responseKey,
  ) {
    final name = field.name;
    final given = parent.byResponse ? responseKey ?? name : name;
    if (parent.fixed.containsKey(given)) {
      return _wrap(
        parent.fixed[given],
        parent,
        field,
        args,
        byResponse: parent.byResponse,
      );
    }
    if (model.keyOf(parent.type) == field) return _typedId(field, parent.id);

    final changed = store.valuesOf(parent.type.name, parent.id);
    if (changed.containsKey(name)) {
      return _wrap(changed[name], parent, field, args);
    }
    final record = model.recordOf(parent.type, parent.id);
    if (record.containsKey(name)) {
      return _wrap(record[name], parent, field, args);
    }
    final known = _valuesInId(parent);
    if (known.containsKey(name)) return _fromText(field, known[name]!);
    final (isFixed, value) = model.fixed(parent.type, name);
    if (isFixed) return _wrap(value, parent, field, args);
    return _generate(parent, field, args);
  }

  /// The type of an ID in the response follows the schema.
  Object _typedId(FieldDef field, String id) =>
      field.type.named == 'Int' ? int.tryParse(id) ?? id : id;

  Object? _fromText(FieldDef field, String text) => switch (field.type.named) {
    'Int' => int.tryParse(text),
    'Float' => double.tryParse(text),
    'Boolean' => text == 'true',
    _ => text,
  };

  int seedOf(MockObject object) => mixText(
    mixText(settings.seed, object.type.name),
    object.id,
  );

  Sample sampleOf(MockObject parent, String field, [int item = 0]) {
    final seed = seedOf(parent);
    return Sample(
      seed: seed,
      index: parent.index,
      typeName: parent.type.name,
      now: settings.today,
      valueSeed: mix(mixText(seed, field), item),
    );
  }

  /// The result of [rule] for [field], or for one [item] of its list.
  Object? _evaluate(
    MockValue rule,
    MockObject parent,
    FieldDef field,
    Map<String, Object?> args, [
    int item = 0,
  ]) {
    final sample = sampleOf(parent, field.name, item);
    return rule is CustomValue
        ? rule.create(
            MockField(
              typeName: parent.type.name,
              fieldName: field.name,
              id: parent.id,
              args: args,
              draw: sample.draw,
            ),
          )
        : Model.evaluate(rule, sample, field.name);
  }

  /// Turns a configured or stored [value] into what the executor expects.
  Object? _wrap(
    Object? value,
    MockObject parent,
    FieldDef field,
    Map<String, Object?> args, {
    bool byResponse = false,
  }) {
    final shape = model.shapeOf(field);
    if (value is CustomValue) {
      return _wrap(
        _evaluate(value, parent, field, args),
        parent,
        field,
        args,
        byResponse: byResponse,
      );
    }
    if (value == null) return null;
    if (shape == null) {
      return _wrapOne(
        value is MockValue
            ? Model.evaluate(value, sampleOf(parent, field.name), field.name)
            : value,
        schema.types[field.type.named]!,
        parent,
        field,
        args,
        byResponse: byResponse,
      );
    }
    if (shape.kind != ListKind.plain && value is Map<String, Object?>) {
      // Fixed values for the connection itself, such as a total.
      final page = _list(parent, field, shape, args)! as MockPage;
      return MockPage(
        page.type,
        page.shape,
        page.slice,
        MockObject(
          page.type,
          page.base.id,
          index: parent.index,
          fixed: value,
          byResponse: byResponse,
        ),
      );
    }
    final List<Object?> values;
    if (value is MockValue) {
      final made = {
        for (var i = 0; i < 3; i++)
          Model.evaluate(value, sampleOf(parent, field.name, i), field.name),
      };
      values = _nested(field.type, [...made])! as List<Object?>;
    } else if (value is Iterable) {
      values = [...value];
    } else {
      throw FieldFailure(
        'The fixed value for "${parent.type}.${field.name}" must be a list.',
      );
    }
    return _page(parent, field, shape, args, [
      for (final (index, item) in values.indexed)
        item == null
            ? null
            : _wrapOne(
                item is MockValue
                    ? _evaluate(item, parent, field, args, index)
                    : item,
                shape.element,
                parent,
                field,
                const {},
                position: index,
                byResponse: byResponse,
              ),
    ]);
  }

  Object? _wrapOne(
    Object? value,
    SchemaType type,
    MockObject parent,
    FieldDef field,
    Map<String, Object?> args, {
    int? position,
    bool byResponse = false,
  }) {
    if (value == null) return null;
    if (type.isLeaf) {
      return value is DateTime ? printDateTime(value.toUtc()) : value;
    }
    switch (value) {
      case MockObject():
        return value;
      case Ref():
        final target = schema.types[value.type];
        if (target == null || store.isDeleted(value.type, value.id)) {
          // Something has to be there if the schema says so.
          return field.type.isNonNull && position == null
              ? _one(parent, field, type, const {})
              : null;
        }
        return object(target, value.id);
      case Map<String, Object?>():
        var target = type;
        final typeName = value['__typename'];
        if (typeName is String) {
          final named = schema.types[typeName];
          if (named == null || !schema.isPossible(type, typeName)) {
            throw FieldFailure(
              '"$typeName" is not a possible type of "$type".',
            );
          }
          target = named;
        } else if (type.isAbstract) {
          final members = model.membersOf(type);
          if (members.length != 1) {
            throw FieldFailure(
              'The fixed value for "${parent.type}.${field.name}" needs a '
              '"__typename", because "$type" can be several types.',
            );
          }
          target = members.single;
        }
        final key = model.keyOf(target);
        final id = key == null ? null : value[key.name];
        if (id != null) {
          return object(target, '$id', fixed: value, byResponse: byResponse);
        }
        final base = _one(parent, field, target, args, position: position);
        return MockObject(
          target,
          base?.id ?? '${parent.type}.${parent.id}.${field.name}',
          index: base?.index ?? 1,
          fixed: value,
          byResponse: byResponse,
        );
      case String() || int():
        return find(type, '$value');
      default:
        throw FieldFailure(
          'The fixed value for "${parent.type}.${field.name}" must be a map '
          'with fields of "$type", or an ID.',
        );
    }
  }

  // --- Generating ------------------------------------------------------------

  Object? _generate(
    MockObject parent,
    FieldDef field,
    Map<String, Object?> args,
  ) {
    final nullable = !field.type.isNonNull;
    if (nullable && !schema.isRoot(parent.type.name)) {
      final draw = Draw(mixText(seedOf(parent), '${field.name}?'));
      final chance = isUsuallyNull(field.name) ? 0.9 : settings.nullChance;
      if (draw.chance(chance)) return null;
    }
    final shape = model.shapeOf(field);
    if (shape != null) {
      return _nested(field.type, _list(parent, field, shape, args));
    }
    final type = schema.types[field.type.named]!;
    if (type.isLeaf) return _leaf(parent, field, type);
    return _one(parent, field, type, args);
  }

  Object? _leaf(
    MockObject parent,
    FieldDef field,
    SchemaType type, [
    int item = 0,
  ]) {
    final sample = sampleOf(parent, field.name, item);
    if (type.kind == TypeKind.enumeration) {
      return sample.draw.pick([...type.enumValues.keys]);
    }
    if (_idOfRelated(parent, field) case final id?) {
      return _typedId(field, id);
    }
    if (settings.scalars.containsKey(type.name)) {
      final rule = settings.scalars[type.name];
      final value = rule is CustomValue
          ? rule.create(
              MockField(
                typeName: parent.type.name,
                fieldName: field.name,
                id: parent.id,
                args: const {},
                draw: sample.draw,
              ),
            )
          : Model.evaluate(rule, sample, field.name);
      return value is DateTime ? printDateTime(value.toUtc()) : value;
    }
    if (type.name == 'ID') {
      return '${parent.type}-${field.name}-${parent.index + item}';
    }
    if (builtInScalars.contains(type.name)) {
      return builtInSample(type.name, field.name, sample);
    }
    return customSample(type.name, field.name, sample) ??
        (throw FieldFailure(missingScalarRule(type.name)));
  }

  /// `authorId` is the ID of the object in `author`, if there is one.
  String? _idOfRelated(MockObject parent, FieldDef field) {
    final words = splitName(field.name);
    if (words.length < 2 || words.last != 'id') return null;
    if (!const {'ID', 'String', 'Int'}.contains(field.type.named)) return null;
    final name = field.name.replaceFirst(RegExp(r'_?(id|Id|ID)$'), '');
    final related = parent.type.fields[name];
    if (related != null && model.shapeOf(related) == null) {
      final value = _objectField(parent, related, const {}, null);
      if (value is MockObject && model.isEntity(value.type)) return value.id;
    }
    final type = model.typeNamed(words.take(words.length - 1));
    if (type == null || !model.isEntity(type)) return null;
    final ids = model.idsOf(type);
    if (ids.isEmpty) return null;
    return ids[mixText(seedOf(parent), name) % ids.length];
  }

  /// One object for [field], or null if there is none.
  MockObject? _one(
    MockObject parent,
    FieldDef field,
    SchemaType type,
    Map<String, Object?> args, {
    int? position,
  }) {
    if (schema.isRoot(type.name)) return rootOf(type);
    if (args.isNotEmpty) {
      final (found, object) = _lookUp(type, args);
      if (found) return object ?? _missing(field, type);
    }
    final isCreated = store.isCreated(parent.type.name, parent.id);
    if (isCreated && !field.type.isNonNull && !isPersonName(type.name)) {
      // A new object has no relations that were not given.
      if (model.isEntity(type) || type.isAbstract) return null;
    }
    final hash = mix(mixText(seedOf(parent), field.name), position ?? 0);
    var target = type;
    if (type.isAbstract) {
      var members = model.membersOf(type);
      if (members.isEmpty) return null;
      if (parent.type == schema.mutationType) members = _withoutErrors(members);
      target = _requested(members, args) ?? members[hash % members.length];
      if (args.isNotEmpty) {
        final (found, object) = _lookUp(target, args);
        if (found) return object ?? _missing(field, target);
      }
    }
    if (!model.isEntity(target)) {
      final place = '${parent.type}.${parent.id}.${field.name}';
      return MockObject(
        target,
        position == null ? place : '$place.$position',
        index: position == null ? parent.index : position + 1,
      );
    }
    final ids = model.idsOf(target);
    if (ids.isEmpty) return null;
    final int start;
    if (schema.isRoot(parent.type.name) || isCreated) {
      // The first user is the one in "viewer", who also made the new objects.
      start = position ?? 0;
    } else if (position == null && model.isInverse(parent.type, field)) {
      if (target == parent.type) {
        // A tree in which every object has up to three children.
        start = parent.index ~/ 3 - 1;
        if (start < 0 && !field.type.isNonNull) return null;
      } else {
        start = parent.index - 1 + mixText(settings.seed, field.name);
      }
    } else {
      start = hash;
    }
    // A deleted object is replaced by the next one if the field needs one.
    for (var i = 0; i < ids.length; i++) {
      final id = ids[(start + i) % ids.length];
      final isSelf = target == parent.type && id == parent.id;
      if (!isSelf && !store.isDeleted(target.name, id)) {
        return object(target, id);
      }
      if (!isSelf && !field.type.isNonNull) return null;
    }
    final id = ids[start % ids.length];
    return store.isDeleted(target.name, id) ? null : object(target, id);
  }

  Null _missing(FieldDef field, SchemaType type) => field.type.isNonNull
      ? throw FieldFailure('There is no "$type" with this ID.')
      : null;

  List<SchemaType> _withoutErrors(List<SchemaType> members) {
    final good = [
      for (final type in members)
        if (!isErrorName(type.name)) type,
    ];
    return good.isEmpty ? members : good;
  }

  /// `search(type: REPOSITORY)` asks for one member of a union.
  SchemaType? _requested(List<SchemaType> members, Map<String, Object?> args) {
    for (final name in const ['type', 'kind', '__typename', 'typename']) {
      final value = args[name];
      if (value is! String) continue;
      final plain = splitName(value.toLowerCase()).join();
      for (final member in members) {
        if (member.name.toLowerCase() == plain) return member;
      }
    }
    return null;
  }

  /// Finds one object by its ID or by other arguments, such as `login`.
  (bool, MockObject?) _lookUp(SchemaType type, Map<String, Object?> args) {
    final flat = flatten(args);
    final key = model.keyOf(type);
    final ids = {
      'id', 'ID', '_id', ?key?.name, //
      '${type.name[0].toLowerCase()}${type.name.substring(1)}Id',
    };
    for (final name in ids) {
      final value = flat[name];
      if (value is String || value is int) {
        return (true, find(type, '$value'));
      }
    }
    if (key == null) return (false, null);
    final wanted = <String, Object>{};
    for (final MapEntry(key: name, :value) in flat.entries) {
      final field = type.fields[name];
      if (value == null || field == null || field.type.isList) continue;
      if (!schema.types[field.type.named]!.isLeaf) continue;
      if (value is String || value is num || value is bool) {
        wanted[name] = value;
      }
    }
    if (wanted.isEmpty) return (false, null);
    for (final candidate in all(type)) {
      final matches = wanted.entries.every(
        (e) =>
            '${_objectField(candidate, type.fields[e.key]!, const {}, null)}' ==
            '${e.value}',
      );
      if (matches) return (true, candidate);
    }
    // Nothing has these values, so the ID carries them. The object is then the
    // same one when it is looked up by its ID.
    if (key.type.named == 'Int') {
      // shortcut: the values are lost when a number is the ID, so such an
      // object only has them here. Set a record in the settings instead.
      return (
        true,
        MockObject(
          type,
          '${100000 + mixText(0, '$wanted') % 1000000}',
          index: 1 + mixText(0, '$wanted') % 1000,
          fixed: wanted,
        ),
      );
    }
    final query = Uri(
      queryParameters: {
        for (final MapEntry(:key, :value) in wanted.entries) key: '$value',
      },
    ).query;
    return (true, find(type, '$type-$query'));
  }

  Map<String, String> _valuesInId(MockObject object) {
    if (!object.id.contains('=')) return const {};
    final prefix = '${object.type}-';
    if (!object.id.startsWith(prefix)) return const {};
    final query = object.id.substring(prefix.length);
    if (!_query.hasMatch(query)) return const {};
    try {
      return Uri.splitQueryString(query);
    } on FormatException {
      return const {};
    }
  }

  // --- Lists -----------------------------------------------------------------

  /// Puts each item of a generated [list] in a list of its own for every
  /// further level of [type], such as `[[Int]]`.
  static Object? _nested(TypeRef type, Object? list) {
    if (type.nullable case ListRef(
      of: final item,
    ) when item.isList && list is List) {
      return [
        for (final value in list) _nested(item, [value]),
      ];
    }
    return list;
  }

  Object? _list(
    MockObject parent,
    FieldDef field,
    ListShape shape,
    Map<String, Object?> args,
  ) {
    final element = shape.element;
    if (element.isLeaf) {
      final draw = Draw(mixText(seedOf(parent), '${field.name}#'));
      final values = {
        for (var i = 0; i < 2 + draw.below(3); i++)
          _leaf(parent, field, element, i),
      }.toList();
      return shape.kind == ListKind.plain
          ? values
          : _page(parent, field, shape, args, values);
    }
    if (schema.isRoot(element.name)) return [rootOf(element)];
    final byId = args['ids'];
    if (shape.kind == ListKind.plain && byId is List) {
      // Keeps the order, and null for what does not exist.
      return [
        for (final id in byId) id == null ? null : find(element, '$id'),
      ];
    }
    final isPaged =
        shape.kind != ListKind.plain || field.args.keys.any(isPagingName);
    final candidates = _candidates(parent, field, element, args, isPaged);
    final filter = Filter(this, element);
    return _page(parent, field, shape, args, [
      for (final item in candidates)
        if (filter.matches(item, args)) item,
    ]);
  }

  /// Every object the list could return, before filters and paging.
  List<MockObject> _candidates(
    MockObject parent,
    FieldDef field,
    SchemaType element,
    Map<String, Object?> args,
    bool isPaged,
  ) {
    final isRoot = schema.isRoot(parent.type.name);
    final hash = mixText(seedOf(parent), field.name);
    if (element.isAbstract) {
      var members = model.membersOf(element);
      if (_requested(members, args) case final type?) members = [type];
      if (members.length > _maxMembers) {
        members = members.sublist(0, _maxMembers);
      }
      if (members.isEmpty) return const [];
      final count = isRoot || isPaged ? 25 : 3 + hash % 3;
      final created = isRoot
          ? [
              for (final type in members)
                for (final id in store.createdOf(type.name)) object(type, id),
            ]
          : const <MockObject>[];
      return [
        ...created,
        for (var i = 0; i < count; i++)
          ?_member(parent, field, members, i, isRoot ? 0 : hash),
      ];
    }
    if (!model.isEntity(element)) {
      final count = isRoot || isPaged
          ? model.countOf(element)
          : settings.types[element.name]?.count ?? 2 + hash % 3;
      return [
        for (var i = 0; i < count; i++)
          ?_one(parent, field, element, const {}, position: i),
      ];
    }
    if (isRoot) return all(element);
    final inverse = model.inverseOf(parent.type, field);
    if (inverse != null) return _childrenOf(parent, element, inverse);
    // An object that was just created has no relations yet.
    if (store.isCreated(parent.type.name, parent.id)) return const [];
    final ids = model.idsOf(element);
    final count = isPaged ? ids.length : 2 + hash % 4;
    return [
      for (var i = 0; i < count && i < ids.length; i++)
        if (ids[(hash + i) % ids.length] case final id
            when !store.isDeleted(element.name, id) &&
                !(element == parent.type && id == parent.id))
          object(element, id),
    ];
  }

  final Map<FieldDef, Map<String, List<MockObject>>> _children = Map.identity();
  int _childrenAt = -1;

  /// The objects whose field [inverse] returns [parent]. Looks at every child
  /// once, and again after a change.
  List<MockObject> _childrenOf(
    MockObject parent,
    SchemaType element,
    FieldDef inverse,
  ) {
    if (_childrenAt != store.changes) {
      _childrenAt = store.changes;
      _children.clear();
    }
    final known = _children[inverse];
    if (known != null) return known[parent.id] ?? const [];
    final byParent = <String, List<MockObject>>{};
    for (final child in all(element)) {
      final back = _objectField(child, inverse, const {}, null);
      if (back is MockObject) {
        byParent.putIfAbsent(back.id, () => []).add(child);
      }
    }
    _children[inverse] = byParent;
    return byParent[parent.id] ?? const [];
  }

  MockObject? _member(
    MockObject parent,
    FieldDef field,
    List<SchemaType> members,
    int position,
    int offset,
  ) {
    final type = members[(position + offset) % members.length];
    final nth = position ~/ members.length;
    if (!model.isEntity(type)) {
      return _one(parent, field, type, const {}, position: position);
    }
    final ids = model.idsOf(type);
    if (nth >= ids.length) return null;
    final id = ids[(nth + offset) % ids.length];
    // A list of the query already starts with the created objects.
    final isListed =
        schema.isRoot(parent.type.name) && store.isCreated(type.name, id);
    return isListed || store.isDeleted(type.name, id) ? null : object(type, id);
  }

  /// Cuts the page out of [items] that the arguments ask for.
  Object _page(
    MockObject parent,
    FieldDef field,
    ListShape shape,
    Map<String, Object?> args,
    List<Object?> items,
  ) {
    final slice = Slice.of(
      items,
      Filter(this, shape.element).pagingOf(args),
      idOf: (item) => switch (item) {
        MockObject(:final type, :final id) when model.isEntity(type) => id,
        _ => null,
      },
      defaultSize: shape.kind == ListKind.plain ? null : _connectionSize,
      maxSize: settings.limits.listLength,
    );
    if (shape.kind == ListKind.plain) return slice.items;
    final type = schema.types[field.type.named]!;
    final base = MockObject(
      type,
      '${parent.type}.${parent.id}.${field.name}',
      index: parent.index,
    );
    return MockPage(type, shape, slice, base);
  }

  /// A list without items, in the shape of [field]. Null if it has none.
  Object? emptyList(Object? source, FieldDef field) {
    final shape = model.shapeOf(field);
    if (shape == null) return null;
    final parent = switch (source) {
      MockObject() => source,
      _ => MockObject(schema.queryType, 'empty', index: 1),
    };
    return _page(parent, field, shape, const {}, const []);
  }

  Object? _pageField(
    MockPage page,
    FieldDef field,
    Map<String, Object?> args,
    String? responseKey,
  ) {
    final given = page.base.byResponse ? responseKey ?? field.name : field.name;
    if (page.base.fixed.containsKey(given)) {
      return _objectField(page.base, field, args, responseKey);
    }
    final slice = page.slice;
    final type = schema.types[field.type.named]!;
    if (field.type.isList) {
      if (type.fields.containsKey('node') && type != page.shape.element) {
        return [
          for (final (i, item) in slice.items.indexed)
            MockEdge(
              type,
              item,
              slice.cursorOf(i),
              MockObject(type, '${page.base.id}.$i', index: i + 1),
            ),
        ];
      }
      if (type == page.shape.element) return slice.items;
    }
    if (type.kind == TypeKind.object &&
        !model.isEntity(type) &&
        type.fields.keys.any(isPageValue)) {
      return MockPage(type, page.shape, slice, page.base);
    }
    final (known, value) = slice.valueOf(field.name);
    final isCount = type.name == 'Int' && splitName(field.name).last == 'count';
    return known && type.isLeaf
        ? value
        : isCount
        ? slice.total
        : _objectField(page.base, field, args, responseKey);
  }

  // --- Mutation results ------------------------------------------------------

  /// Puts [object] in the place the return type of [field] has for it.
  Object? result(
    MockObject parent,
    FieldDef field,
    MockObject object,
    Map<String, Object?> args,
  ) {
    final value = _resultOf(parent, field, object, args);
    return field.type.isList ? [value] : value;
  }

  Object? _resultOf(
    MockObject parent,
    FieldDef field,
    MockObject object,
    Map<String, Object?> args,
  ) {
    var type = schema.types[field.type.named]!;
    if (type.isLeaf) {
      return switch (type.name) {
        'Boolean' => true,
        'Int' => int.tryParse(object.id) ?? 1,
        'ID' || 'String' => object.id,
        _ => _leaf(parent, field, type),
      };
    }
    if (schema.isPossible(type, object.type.name)) return object;
    if (type.isAbstract) {
      final members = _withoutErrors(model.membersOf(type));
      type = members.firstWhere(
        (m) => m.fields.values.any((f) => f.type.named == object.type.name),
        orElse: () => members.first,
      );
    }
    final base = MockObject(
      type,
      '${parent.type}.${field.name}.${object.id}',
      index: object.index,
    );
    return MockPayload(type, object, base, args);
  }

  Object? _payloadField(
    MockPayload payload,
    FieldDef field,
    Map<String, Object?> args,
    String? responseKey,
  ) {
    final object = payload.object;
    final type = schema.types[field.type.named]!;
    if (type.isComposite && schema.isPossible(type, object.type.name)) {
      return field.type.isList ? [object] : object;
    }
    if (isErrorName(field.name) || isErrorName(type.name)) {
      return field.type.isList && field.type.isNonNull
          ? const <Object?>[]
          : null;
    }
    final node = type.fields['node'];
    if (node != null && node.type.named == object.type.name) {
      final edge = MockEdge(
        type,
        object,
        Slice.cursor(0, object.id),
        MockObject(type, '${payload.base.id}.${field.name}', index: 1),
      );
      return field.type.isList ? [edge] : edge;
    }
    if (type.isLeaf && !field.type.isList) {
      final words = splitName(field.name);
      if (field.name == 'clientMutationId') {
        return flatten(payload.args)['clientMutationId'];
      }
      if (type.name == 'Boolean' &&
          const {'success', 'ok', 'deleted', 'done', 'succeeded'}.contains(
            words.last,
          )) {
        return true;
      }
      if (words.last == 'id' && const {'ID', 'String'}.contains(type.name)) {
        return object.id;
      }
    }
    return _objectField(payload.base, field, args, responseKey);
  }
}

/// Whether a type or field is there to report a problem.
bool isErrorName(String name) => splitName(name).any(
  const {
    'error', 'errors', 'problem', 'problems', 'failure', 'failures', //
    'exception', 'violations',
  }.contains,
);

/// Explains how to add a rule for the custom scalar [name].
String missingScalarRule(String name) =>
    'There is no rule for the custom scalar "$name". Add one to the settings '
    'file:\n\n'
    'scalars:\n'
    '  $name: "some value"\n\n'
    'or, for a different value each time, {\$pattern: "ab-####"}. In Dart: '
    'MockSettings(scalars: {\'$name\': MockValue.pattern(\'ab-####\')}).';
