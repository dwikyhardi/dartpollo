import 'package:source_span/source_span.dart';

import 'data/model.dart';
import 'data/mutations.dart';
import 'data/samples.dart';
import 'data/value.dart';
import 'engine/literals.dart';
import 'engine/schema.dart';
import 'engine/suggestions.dart';
import 'engine/values.dart';
import 'settings.dart';

/// A problem and the setting it belongs to, such as `types.User.fields`.
typedef Problem = (List<String> path, String message);

String spanKey(List<Object> path) => path.join('\u0000');

/// Why [name] cannot be in [MockServerSettings.allowedHosts], or null.
String? allowedHostProblem(String name) {
  // A name with a leading dot needs two parts, so that it cannot allow a whole
  // top-level domain such as ".com".
  final isName = RegExp(
    r'^\.?[a-z0-9-]+(\.[a-z0-9-]+)*$',
    caseSensitive: false,
  ).hasMatch(name);
  if (isName && !RegExp(r'^\.[^.]+$').hasMatch(name)) return null;
  return '"$name" cannot be in "allowedHosts". Write a host name that points '
      'to this computer, such as "shop.test", or ".shop.test" for every name '
      'under it. "*" and empty names are not allowed.';
}

/// Why [origin] cannot be in [MockServerSettings.origins], or null.
String? originProblem(String origin) {
  if (origin == '*' || origin == 'null') return null;
  final uri = Uri.tryParse(origin.contains('://') ? origin : '//$origin');
  final isOrigin =
      uri != null &&
      uri.host.isNotEmpty &&
      uri.path.isEmpty &&
      !uri.hasQuery &&
      !uri.hasFragment &&
      uri.userInfo.isEmpty;
  if (isOrigin) return null;
  return '"$origin" is not an origin. Write "*", an address without a path, '
      'such as "https://app.example.com", or a host name, such as '
      '"localhost".';
}

/// Everything in [settings] that does not fit [schema].
List<String> checkSettings(MockSettings settings, Schema schema) {
  final check = _Check(settings, schema)..run();
  return [
    for (final (path, message) in check.problems)
      _located(settings.spans, path, message),
  ];
}

/// Adds the file and line, or the name of the setting if there is no file.
String _located(
  Map<String, SourceSpan> spans,
  List<String> path,
  String message,
) {
  for (var length = path.length; length > 0; length--) {
    final span = spans[spanKey(path.sublist(0, length))];
    if (span != null) return describeProblem(span, message);
  }
  return path.isEmpty ? message : '${path.join('.')}: $message';
}

String describeProblem(SourceSpan span, String message) =>
    '${span.sourceUrl ?? 'settings'}:${span.start.line + 1}:'
    '${span.start.column + 1}: $message';

/// Why [failure] cannot happen with [schema], or an empty list.
List<String> checkFailure(MockFailure failure, Schema schema) {
  final target = failure.field;
  if (target == null) return const [];
  final dot = target.indexOf('.');
  final name = target.substring(dot + 1);
  if (dot < 0) {
    final names = {
      for (final type in schema.types.values)
        if (!type.name.startsWith('__')) ...type.fields.keys,
    };
    if (names.contains(name)) return const [];
    return ['No type has a field "$name".${didYouMean(suggest(name, names))}'];
  }
  final typeName = target.substring(0, dot);
  final type = schema.types[typeName];
  if (type == null) {
    final hint = didYouMean(suggest(typeName, schema.types.keys));
    return ['The schema has no type "$typeName".$hint'];
  }
  final field = type.fields[name];
  if (field == null) {
    final hint = didYouMean(suggest(name, type.fields.keys));
    return ['Type "$typeName" has no field "$name".$hint'];
  }
  if (failure.empty) {
    final returned = schema.types[field.type.named]!;
    final hasList =
        field.type.isList || returned.fields.values.any((f) => f.type.isList);
    if (!hasList) return ['"$target" is not a list, so it cannot be empty.'];
  }
  return const [];
}

/// Why [values] cannot be fields of [type].
List<Problem> checkValues(
  Schema schema,
  SchemaType type,
  Map<String, Object?> values,
  String owner,
) {
  final check = _Check(const MockSettings(), schema)
    .._fields(type, values, [owner]);
  return check.problems;
}

class _Check {
  _Check(this.settings, this.schema);

  static const _maxProblems = 20;

  final MockSettings settings;
  final Schema schema;
  final List<Problem> problems = [];

  void _add(List<String> path, String message) {
    if (problems.length < _maxProblems) problems.add((path, message));
  }

  void _unknown(List<String> path, String message, Iterable<String> options) =>
      _add(path, '$message${didYouMean(suggest(path.last, options))}');

  void run() {
    _ranges();
    for (final MapEntry(:key, :value) in settings.scalars.entries) {
      final type = schema.types[key];
      if (type?.kind != TypeKind.scalar) {
        _unknown(
          ['scalars', key],
          'The schema has no scalar "$key".',
          schema.types.values
              .where((t) => t.kind == TypeKind.scalar)
              .map((t) => t.name),
        );
      }
      _rule(['scalars', key], value);
    }
    settings.types.forEach(_type);
    settings.mutations.forEach(_mutation);
    for (final (index, failure) in settings.failures.indexed) {
      for (final message in [
        ...failure.problems,
        ...checkFailure(failure, schema),
      ]) {
        _add(['failures', '$index'], message);
      }
    }
  }

  void _ranges() {
    void positive(List<String> path, int? value, [int min = 1]) {
      if (value != null && value < min) {
        _add(path, '"${path.last}" must be $min or more.');
      }
    }

    if (settings.nullChance.isNaN ||
        settings.nullChance < 0 ||
        settings.nullChance > 1) {
      _add(['nullChance'], '"nullChance" must be from 0 to 1.');
    }
    final limits = settings.limits;
    positive(['limits', 'requestBytes'], limits.requestBytes);
    positive(['limits', 'listLength'], limits.listLength);
    final server = settings.server;
    if (server.port case final port? when port < 0 || port > 65535) {
      _add(['server', 'port'], '"port" must be from 0 to 65535.');
    }
    if (!RegExp(r'^/[A-Za-z0-9/_.~-]*$').hasMatch(server.path) ||
        server.path.startsWith('/control') ||
        server.path == '/healthz') {
      _add(
        ['server', 'path'],
        '"path" must start with "/", such as "/graphql", and must not be '
        '"/control" or "/healthz".',
      );
    }
    for (final origin in server.origins) {
      if (originProblem(origin) case final problem?) {
        _add(['server', 'origins'], problem);
      }
    }
    for (final name in server.allowedHosts) {
      if (allowedHostProblem(name) case final problem?) {
        _add(['server', 'allowedHosts'], problem);
      }
    }
  }

  void _type(String name, MockType settings) {
    final path = ['types', name];
    final type = schema.types[name];
    if (type == null || !type.isComposite) {
      _unknown(
        path,
        type == null
            ? 'The schema has no type "$name".'
            : '"$name" is ${describeKind(type)}, so it has no fields to set.',
        schema.types.values.where((t) => t.isComposite).map((t) => t.name),
      );
      return;
    }
    if (settings.members.isNotEmpty && !type.isAbstract) {
      _add(
        [...path, 'members'],
        '"members" is for interfaces and unions, but "$name" is '
        '${describeKind(type)}.',
      );
    }
    for (final member in settings.members) {
      if (type.isAbstract && !schema.isPossible(type, member)) {
        _add(
          [...path, 'members'],
          '"$member" is not a possible type of "$name".'
          '${didYouMean(suggest(member, [for (final t in schema.possibleTypes(type)) t.name]))}',
        );
      }
    }
    if (settings.count case final count? when count < 0 || count > 100000) {
      _add([...path, 'count'], '"count" must be from 0 to 100000.');
    }
    if (settings.key case final key?) {
      final field = type.fields[key];
      if (field == null) {
        _add(
          [...path, 'key'],
          'Type "$name" has no field "$key".'
          '${didYouMean(suggest(key, type.fields.keys))}',
        );
      } else if (field.type.isList || !schema.types[field.type.named]!.isLeaf) {
        _add([...path, 'key'], '"$key" does not hold one plain value.');
      }
    }
    _fields(type, settings.fields, [...path, 'fields']);
    for (final (index, record) in settings.records.indexed) {
      _fields(type, record, [...path, 'records', '$index']);
    }
    if (settings.records.isNotEmpty) {
      final model = Model(schema, this.settings);
      if (!model.isEntity(type)) {
        _add(
          [...path, 'records'],
          type.isAbstract
              ? '"$name" is ${describeKind(type)}. Set records on its object '
                    'types.'
              : 'Type "$name" has no ID. Set "key" to the field that '
                    'identifies it.',
        );
      }
    }
  }

  void _fields(
    SchemaType type,
    Map<String, Object?> values,
    List<String> path,
  ) {
    for (final MapEntry(:key, :value) in values.entries) {
      if (key == '__typename') continue;
      final field = type.fields[key];
      if (field == null) {
        _unknown(
          [...path, key],
          'Type "$type" has no field "$key".',
          type.fields.keys,
        );
        continue;
      }
      _value(field.type, value, [...path, key]);
    }
  }

  void _value(TypeRef ref, Object? value, List<String> path) {
    if (value is MockValue) {
      _rule(path, value);
      if (value is OneOfValue) {
        for (final option in value.options) {
          _value(
            ref.isList ? (ref.nullable as ListRef).of : ref,
            option,
            path,
          );
        }
      }
      return;
    }
    if (value == null) {
      if (ref.isNonNull) {
        _add(path, '"${path.last}" cannot be null, its type is "$ref".');
      }
      return;
    }
    final type = schema.types[ref.named]!;
    final nullable = ref.nullable;
    if (nullable is ListRef) {
      if (value is Iterable) {
        for (final item in value) {
          _value(nullable.of, item, path);
        }
      } else {
        _add(path, '"${path.last}" must be a list, its type is "$ref".');
      }
      return;
    }
    if (type.isLeaf) {
      if (value is DateTime) return;
      try {
        coerceOutput(type, value);
      } on OutputError catch (e) {
        _add(
          path,
          '${e.message}.'
          '${type.kind == TypeKind.enumeration ? didYouMean(suggest('$value', type.enumValues.keys)) : ''}',
        );
      }
      return;
    }
    if (value is Map<String, Object?>) {
      final name = value['__typename'];
      final target = name is String ? schema.types[name] : type;
      if (target == null || !schema.isPossible(type, target.name)) {
        if (target != type) {
          _add(path, '"$name" is not a possible type of "$type".');
        }
        return;
      }
      _fields(target, value, path);
    } else if (value is Iterable) {
      // A list for a connection.
      final hasList = type.fields.values.any((f) => f.type.isList);
      if (!hasList) _add(path, '"${path.last}" must be one "$type".');
    } else if (value is! String && value is! int) {
      _add(
        path,
        '"${path.last}" must be an ID or a map with fields of "$type", not '
        '${inspect(value)}.',
      );
    }
  }

  void _rule(List<String> path, Object? rule) {
    switch (rule) {
      case LikeValue(:final kind) when !kinds.containsKey(kind):
        _add(
          path,
          'There is no kind of value named "$kind".'
          '${didYouMean(suggest(kind, kinds.keys))} '
          'These exist: ${(kinds.keys.toList()..sort()).join(', ')}.',
        );
      case OneOfValue(:final options) when options.isEmpty:
        _add(path, 'Give at least one value to choose from.');
      case BetweenValue(:final min, :final max) when min > max:
        _add(path, 'The first number must not be larger than the second.');
      default:
    }
  }

  void _mutation(String name, MockMutation mutation) {
    final path = ['mutations', name];
    final field = schema.mutationType?.fields[name];
    if (field == null) {
      _unknown(
        path,
        'The schema has no mutation "$name".',
        schema.mutationType?.fields.keys ?? const [],
      );
      return;
    }
    if (mutation.type case final typeName?) {
      final type = schema.types[typeName];
      if (type?.kind != TypeKind.object) {
        _add(
          [...path, 'type'],
          'The schema has no object type "$typeName".'
          '${didYouMean(suggest(typeName, schema.types.keys))}',
        );
        return;
      }
      if (!Model(schema, settings).isEntity(type!)) {
        _add(
          [...path, 'type'],
          'Type "$typeName" has no ID. Choose a field for it with '
          'types: {$typeName: {key: ...}}.',
        );
      }
      _fields(type, mutation.set, [...path, 'set']);
    } else if (mutation.set.isNotEmpty) {
      final type = Mutations(Model(schema, settings)).plans[name]?.type;
      if (type != null) _fields(type, mutation.set, [...path, 'set']);
    }
    if (mutation.id case final id?) {
      var inputs = field.args;
      for (final part in id.split('.')) {
        final input = inputs[part];
        if (input == null) {
          _add(
            [...path, 'id'],
            '"$name" has no argument "$id".'
            '${didYouMean(suggest(part, inputs.keys))}',
          );
          break;
        }
        inputs = schema.types[input.type.named]!.inputFields;
      }
    }
  }
}
