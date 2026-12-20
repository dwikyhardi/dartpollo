import '../engine/execute.dart' show FieldFailure;
import '../engine/schema.dart';
import '../settings.dart';
import 'model.dart';
import 'objects.dart';
import 'samples.dart';
import 'store.dart';

enum _Use { value, reference, references }

/// Where one argument goes.
typedef _Input = ({List<String> path, FieldDef field, _Use use});

/// What a mutation does with the data, or why that is not clear.
class MutationPlan {
  MutationPlan._(
    this.field,
    this.action, {
    this.type,
    this.id,
    this.single,
    this.reason,
    this.set = const {},
    List<_Input> inputs = const [],
    this.ignored = const [],
  }) : _inputs = inputs;

  MutationPlan._unclear(FieldDef field, String reason)
    : this._(field, MutationAction.none, reason: reason);

  final FieldDef field;
  final MutationAction action;
  final SchemaType? type;

  /// The path of the argument that holds the ID.
  final List<String>? id;

  /// The query field that returns the one object to change, such as `viewer`.
  final String? single;

  /// Why the mutation was not recognised, or null.
  final String? reason;

  final Map<String, Object?> set;
  final List<_Input> _inputs;

  /// Arguments that do not match a field of [type].
  final List<String> ignored;

  bool get isRecognised => reason == null;

  /// One line for the startup report.
  String get description {
    if (reason case final reason?) return reason;
    final which = single != null ? ' in "$single"' : '';
    final names = ignored.take(3).map((name) => '"$name"').join(', ');
    final more = ignored.length > 3 ? ' and ${ignored.length - 3} more' : '';
    final unused = ignored.isEmpty ? '' : ' (no field for $names$more)';
    return switch (action) {
      MutationAction.create => 'creates $type$unused',
      MutationAction.update => 'updates $type$which$unused',
      MutationAction.delete => 'deletes $type$which',
      MutationAction.none => 'changes nothing, as set',
    };
  }
}

/// Works out what each mutation changes, and does it.
class Mutations {
  Mutations(this.model) {
    for (final field
        in model.schema.mutationType?.fields.values ?? const <FieldDef>[]) {
      plans[field.name] = _plan(field);
    }
  }

  static const _creates = {
    'create', 'add', 'insert', 'register', 'new', 'signup', 'post', //
  };
  static const _updates = {
    'update', 'edit', 'modify', 'change', 'set', 'rename', 'patch', 'save', //
  };
  static const _deletes = {'delete', 'remove', 'destroy', 'erase'};

  final Model model;
  final Map<String, MutationPlan> plans = {};

  Schema get schema => model.schema;

  // --- Recognising -----------------------------------------------------------

  MutationPlan _plan(FieldDef field) {
    final configured = model.settings.mutations[field.name];
    if (configured != null) return _configured(field, configured);

    final words = splitName(field.name);
    final (action, noun) = _verb(words);
    if (action == null) {
      return MutationPlan._unclear(
        field,
        'the name does not say whether it creates, updates or deletes',
      );
    }
    if (noun.any(const {'to', 'from', 'with', 'as', 'and', 'by'}.contains)) {
      return MutationPlan._unclear(
        field,
        'the name connects two things, so the change is not clear',
      );
    }
    final (type, single, problem) = _target(field, action, noun);
    if (type == null) return MutationPlan._unclear(field, problem!);
    if (_changesMany(field)) {
      return MutationPlan._unclear(
        field,
        'it changes several objects at once, which is not supported',
      );
    }
    return _complete(field, action, type, single: single);
  }

  (MutationAction?, List<String>) _verb(List<String> words) {
    MutationAction? of(String word) => _creates.contains(word)
        ? MutationAction.create
        : _updates.contains(word)
        ? MutationAction.update
        : _deletes.contains(word)
        ? MutationAction.delete
        : null;
    if (words.isEmpty) return (null, words);
    if (words.length > 1 && words[0] == 'sign' && words[1] == 'up') {
      return (MutationAction.create, words.sublist(2));
    }
    // "createUser", and "userCreate" as some APIs write it.
    final first = of(words.first);
    if (first != null) return (first, words.sublist(1));
    // "likePost" ends with a thing, not with the verb "post".
    final isVerb = const {
      'create', 'add', 'update', 'edit', 'delete', 'remove', //
    }.contains(words.last);
    return (
      isVerb ? of(words.last) : null,
      words.sublist(0, words.length - 1),
    );
  }

  (SchemaType?, String?, String?) _target(
    FieldDef field,
    MutationAction action,
    List<String> noun,
  ) {
    if (noun.isNotEmpty) {
      final named = model.typeNamed(noun);
      if (named != null && named.kind == TypeKind.object) {
        if (model.isEntity(named)) return (named, null, null);
        if (!schema.isRoot(named.name)) {
          return (
            null,
            null,
            'the type "$named" has no ID. Choose a field for it with '
                'types: {$named: {key: ...}}',
          );
        }
      }
      // "updateViewer" belongs to the query field "viewer".
      if (action != MutationAction.create) {
        for (final single in schema.queryType.fields.values) {
          final type = schema.types[single.type.named]!;
          if (splitName(single.name).join() == noun.join() &&
              model.isEntity(type) &&
              model.shapeOf(single) == null &&
              single.args.values.every((a) => !a.isRequired)) {
            return (type, single.name, null);
          }
        }
      }
    }
    final returned = _returned(schema.types[field.type.named]!);
    final what = noun.isEmpty ? 'it' : '"${noun.join(' ')}"';
    if (returned.length == 1) {
      final type = returned.single;
      final typeWords = splitName(type.name).join();
      final isSafe = switch (action) {
        _ when noun.isEmpty => true,
        // "addItem(cartId): Cart" does not create a cart.
        // A payload can hold other objects than the new one.
        MutationAction.create =>
          field.type.named == type.name &&
              _findId(field, type, strict: true) == null &&
              splitName(field.name).first != 'add',
        MutationAction.update =>
          noun.join().startsWith(typeWords) || _findId(field, type) != null,
        _ => false,
      };
      if (isSafe) return (type, null, null);
    }
    return (null, null, 'the type that $what belongs to is not clear');
  }

  /// The object types with an ID in a return type, also inside a payload.
  Set<SchemaType> _returned(SchemaType type) {
    if (type.kind == TypeKind.union) {
      return {
        for (final member in schema.possibleTypes(type))
          if (!isErrorName(member.name)) ..._returned(member),
      };
    }
    if (type.kind != TypeKind.object) return const {};
    if (model.isEntity(type)) return {type};
    return {
      for (final field in type.fields.values)
        if (schema.types[field.type.named]! case final inner
            when !schema.isRoot(inner.name) &&
                model.isEntity(inner) &&
                !isErrorName(inner.name))
          inner,
    };
  }

  bool _changesMany(FieldDef field) => field.args.values.any((arg) {
    if (!arg.type.isList) {
      final input = schema.types[arg.type.named]!;
      return input.inputFields.length == 1 &&
          input.inputFields.values.single.type.isList;
    }
    final type = schema.types[arg.type.named]!;
    return type.kind == TypeKind.inputObject || arg.name == 'ids';
  });

  MutationPlan _configured(FieldDef field, MockMutation mutation) {
    if (mutation.action == MutationAction.none) {
      return MutationPlan._(field, MutationAction.none);
    }
    final noun = _verb(splitName(field.name)).$2;
    final SchemaType? type;
    if (mutation.type case final name?) {
      type = schema.types[name];
    } else {
      type =
          _target(field, mutation.action, noun).$1 ??
          _returned(schema.types[field.type.named]!).firstOrNull;
    }
    if (type == null || !model.isEntity(type)) {
      return MutationPlan._unclear(
        field,
        'set the "type" it changes, which must have an ID',
      );
    }
    return _complete(
      field,
      mutation.action,
      type,
      id: mutation.id?.split('.'),
      set: mutation.set,
      isConfigured: true,
    );
  }

  MutationPlan _complete(
    FieldDef field,
    MutationAction action,
    SchemaType type, {
    String? single,
    List<String>? id,
    Map<String, Object?> set = const {},
    bool isConfigured = false,
  }) {
    final idPath = id ?? _findId(field, type);
    if (action != MutationAction.create && idPath == null && single == null) {
      return MutationPlan._unclear(
        field,
        'no argument holds the ID of the "$type"',
      );
    }
    final inputs = <_Input>[];
    final ignored = <String>[];
    if (action != MutationAction.delete) {
      _readInputs(field.args, type, const [], idPath, inputs, ignored, {});
    }
    if (action == MutationAction.update && inputs.isEmpty && !isConfigured) {
      return MutationPlan._unclear(
        field,
        'no argument matches a field of "$type"',
      );
    }
    return MutationPlan._(
      field,
      action,
      type: type,
      id: single == null ? idPath : null,
      single: single,
      set: set,
      inputs: inputs,
      ignored: ignored,
    );
  }

  /// The argument with the ID of the object. With [strict], only a name that
  /// contains the type counts.
  List<String>? _findId(
    FieldDef field,
    SchemaType type, {
    bool strict = false,
  }) {
    final own = '${type.name[0].toLowerCase()}${type.name.substring(1)}';
    final names = {
      '${own}Id', '${own}ID', '${own}_id', //
      if (!strict) ...{'id', 'ID', '_id', ?model.keyOf(type)?.name},
    };
    var level = <(List<String>, Map<String, InputDef>)>[(const [], field.args)];
    for (var depth = 0; depth < 3; depth++) {
      final next = <(List<String>, Map<String, InputDef>)>[];
      for (final (path, inputs) in level) {
        for (final input in inputs.values) {
          if (input.type.isList) continue;
          final inputType = schema.types[input.type.named]!;
          if (inputType.isLeaf && names.contains(input.name)) {
            return [...path, input.name];
          }
          if (inputType.kind == TypeKind.inputObject) {
            next.add(([...path, input.name], inputType.inputFields));
          }
        }
      }
      level = next;
    }
    return null;
  }

  void _readInputs(
    Map<String, InputDef> definitions,
    SchemaType type,
    List<String> path,
    List<String>? idPath,
    List<_Input> inputs,
    List<String> ignored,
    Set<String> seen,
  ) {
    for (final input in definitions.values) {
      final here = [...path, input.name];
      if (here.join('.') == idPath?.join('.')) continue;
      if (input.name == 'clientMutationId') continue;
      final inputType = schema.types[input.type.named]!;
      // "authorId" also sets "author", so look for that first.
      final related = inputType.isLeaf ? _relatedField(type, input) : null;
      final field = type.fields[input.name];
      if (field != null && related == null) {
        final use = _useOf(input, inputType, field);
        if (use != null) {
          inputs.add((path: here, field: field, use: use));
          continue;
        }
      }
      if (inputType.isLeaf) {
        if (related != null) {
          inputs.add((
            path: here,
            field: related,
            use: input.type.isList ? _Use.references : _Use.reference,
          ));
        } else {
          ignored.add(here.join('.'));
        }
      } else if (!input.type.isList && seen.add(inputType.name)) {
        _readInputs(
          inputType.inputFields,
          type,
          here,
          idPath,
          inputs,
          ignored,
          seen,
        );
      } else {
        ignored.add(here.join('.'));
      }
    }
  }

  _Use? _useOf(InputDef input, SchemaType inputType, FieldDef field) {
    final target = schema.types[field.type.named]!;
    if (target.isLeaf) {
      if (!inputType.isLeaf || input.type.isList != field.type.isList) {
        return null;
      }
      const texts = {'ID', 'String'};
      final fits =
          inputType == target ||
          texts.contains(inputType.name) && texts.contains(target.name) ||
          inputType.name == 'Int' && target.name == 'Float' ||
          inputType.name == 'String' && target.kind == TypeKind.scalar;
      return fits ? _Use.value : null;
    }
    if (inputType.isLeaf) {
      final isId = const {'ID', 'String', 'Int'}.contains(inputType.name);
      if (!isId || !_canFind(target)) return null;
      final shape = model.shapeOf(field);
      if (input.type.isList) return shape == null ? null : _Use.references;
      return shape == null ? _Use.reference : null;
    }
    // A nested input for an object without an ID, such as an address.
    return !model.isEntity(target) &&
            target.kind == TypeKind.object &&
            input.type.isList == field.type.isList
        ? _Use.value
        : null;
  }

  bool _canFind(SchemaType type) => type.isAbstract || model.isEntity(type);

  /// `authorId` belongs to `author`, and `tagIds` to `tags`.
  FieldDef? _relatedField(SchemaType type, InputDef input) {
    final match = RegExp(r'^(.+?)_?(?:Id|ID|id)(s?)$').firstMatch(input.name);
    if (match == null || (match[2] == 's') != input.type.isList) return null;
    final name = match[1]!;
    final names = [
      name,
      if (input.type.isList) ...['${name}s', '${name}es'],
    ];
    for (final candidate in names) {
      final field = type.fields[candidate];
      if (field == null || !_canFind(schema.types[field.type.named]!)) continue;
      if ((model.shapeOf(field) != null) == input.type.isList) return field;
    }
    return null;
  }

  // --- Changing --------------------------------------------------------------

  /// Runs the mutation [field] and returns its result.
  ///
  /// With [remember] off the result looks the same, but nothing is stored.
  Object? run(
    Objects objects,
    MockObject root,
    FieldDef field,
    Map<String, Object?> args, {
    required bool remember,
    String? responseKey,
  }) {
    final plan = plans[field.name]!;
    final type = plan.type;
    if (type == null || root.fixed.containsKey(responseKey)) {
      return objects.read(root, field, args: args, responseKey: responseKey);
    }
    final store = objects.store;
    final MockObject changed;
    if (plan.action == MutationAction.create) {
      final values = _values(objects, plan, args, isNew: true);
      final given = plan.id == null ? null : _at(args, plan.id!);
      final id = '${given ?? freeId(store, type)}';
      if (remember) {
        store.put(type.name, id, values, create: true);
        changed = objects.object(type, id);
      } else {
        changed = objects.object(type, id, fixed: values);
      }
    } else {
      final found = _existing(objects, root, plan, args);
      if (plan.action == MutationAction.delete) {
        // Its values are still needed for the result.
        changed = objects.object(
          type,
          found.id,
          fixed: {...store.valuesOf(type.name, found.id)},
        );
        if (remember) store.delete(type.name, found.id);
      } else {
        final values = _values(objects, plan, args, isNew: false);
        if (remember) {
          store.put(type.name, found.id, values);
          changed = found;
        } else {
          changed = objects.object(type, found.id, fixed: values);
        }
      }
    }
    final returned = schema.types[field.type.named]!;
    if (model.isEntity(returned) && returned != type) {
      // "addComment(postId): Post" returns the post.
      return objects.read(root, field, args: args, responseKey: responseKey);
    }
    return objects.result(root, field, changed, args);
  }

  MockObject _existing(
    Objects objects,
    MockObject root,
    MutationPlan plan,
    Map<String, Object?> args,
  ) {
    if (plan.single case final single?) {
      final field = schema.queryType.fields[single]!;
      final value = objects.read(objects.rootOf(schema.queryType), field);
      if (value is MockObject) return value;
      throw FieldFailure('There is no "$single" to change.');
    }
    final id = _at(args, plan.id!);
    if (id == null) {
      throw FieldFailure(
        '"${plan.id!.join('.')}" is needed to find the object.',
      );
    }
    return objects.find(plan.type!, '$id') ??
        (throw FieldFailure('${plan.type} "$id" was not found.'));
  }

  /// An ID that no object of [type] has or had.
  String freeId(MockStore store, SchemaType type) {
    var number = model.countOf(type) + store.createdOf(type.name).length + 1;
    while (true) {
      final id = model.newId(type, number++);
      final isFree =
          !store.isCreated(type.name, id) &&
          !store.isDeleted(type.name, id) &&
          !model.idsOf(type).contains(id);
      if (isFree) return id;
    }
  }

  Map<String, Object?> _values(
    Objects objects,
    MutationPlan plan,
    Map<String, Object?> args, {
    required bool isNew,
  }) {
    final type = plan.type!;
    final values = <String, Object?>{};
    final key = model.keyOf(type);
    for (final input in plan._inputs) {
      if (input.field == key) continue;
      final name = input.field.name;
      if (!_has(args, input.path)) {
        // What was left out of a new object is empty, not invented.
        if (isNew && !input.field.type.isNonNull) values[name] = null;
        continue;
      }
      final value = _at(args, input.path);
      // Like "not given", because the field cannot be empty.
      if (value == null && input.field.type.isNonNull) continue;
      final target = schema.types[input.field.type.named]!;
      values[name] = switch (input.use) {
        _Use.value => value,
        _Use.reference => value == null ? null : _ref(objects, target, value),
        _Use.references => [
          for (final id in value as List? ?? const [])
            if (id != null) _ref(objects, target, id as Object),
        ],
      };
      // Keep "authorId" in step with "author".
      final id = type.fields['${name}Id'];
      if (input.use == _Use.reference && id != null) values[id.name] = value;
    }
    for (final field in type.fields.values) {
      final text = _moment(objects, field, isNew: isNew);
      if (text != null && !values.containsKey(field.name)) {
        values[field.name] = text;
      }
    }
    return values..addAll(plan.set);
  }

  Ref _ref(Objects objects, SchemaType type, Object id) {
    final target = objects.find(type, '$id');
    if (target == null) throw FieldFailure('$type "$id" was not found.');
    return Ref(target.type.name, target.id);
  }

  /// `createdAt` and `updatedAt` move with every change. The time comes from
  /// the settings and not from the clock, so tests can rely on it.
  Object? _moment(Objects objects, FieldDef field, {required bool isNew}) {
    final type = schema.types[field.type.named]!;
    if (type.kind != TypeKind.scalar || field.type.isList) return null;
    final kind = textKind(field.name, '');
    if (kind != 'updated' && !(isNew && kind == 'created')) return null;
    final now = model.settings.today.add(
      Duration(seconds: objects.store.changes + 1),
    );
    if (type.name == 'Int') return now.millisecondsSinceEpoch ~/ 1000;
    if (type.name == 'Float') return now.millisecondsSinceEpoch / 1000;
    if (type.name == 'String') return asText(now, field.name);
    if (model.settings.scalars.containsKey(type.name)) return null;
    final words = splitName(type.name);
    if (words.contains('time') || words.join().contains('timestamp')) {
      return printDateTime(now);
    }
    return words.contains('date') ? printDate(now) : null;
  }

  static bool _has(Map<String, Object?> args, List<String> path) {
    Object? value = args;
    for (final key in path) {
      if (value is! Map<String, Object?> || !value.containsKey(key)) {
        return false;
      }
      value = value[key];
    }
    return true;
  }

  static Object? _at(Map<String, Object?> args, List<String> path) {
    Object? value = args;
    for (final key in path) {
      if (value is! Map<String, Object?>) return null;
      value = value[key];
    }
    return value;
  }
}
