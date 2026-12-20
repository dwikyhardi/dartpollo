import 'dart:convert';

import 'package:gql/ast.dart';
import 'package:gql/language.dart' as lang;
import 'package:source_span/source_span.dart';

import 'literals.dart';
import 'schema.dart';

/// Resolves the fields of `__schema`, `__type` and the types below them.
Object? resolveIntrospection(
  Schema schema,
  SchemaType type,
  Object? source,
  String field,
  Map<String, Object?> args,
) {
  if (field == '__schema') return schema;
  if (field == '__type') return schema.types[args['name']];
  final all = args['includeDeprecated'] == true;
  return switch ((source, field)) {
    (Schema(), 'description') => schema.description,
    (Schema(), 'types') => schema.types.values,
    (Schema(), 'queryType') => schema.queryType,
    (Schema(), 'mutationType') => schema.mutationType,
    (Schema(), 'subscriptionType') => schema.subscriptionType,
    (Schema(), 'directives') => schema.directives.values,

    (NonNullRef(), 'kind') => 'NON_NULL',
    (ListRef(), 'kind') => 'LIST',
    (NonNullRef(:final of) || ListRef(:final of), 'ofType') => _type(
      schema,
      of,
    ),
    (TypeRef(), _) => null,

    (final SchemaType t, 'kind') => t.kind.graphqlName,
    (final SchemaType t, 'name') => t.name,
    (final SchemaType t, 'description') => t.description,
    (final SchemaType t, 'specifiedByURL') => t.specifiedByUrl,
    (final SchemaType t, 'fields')
        when t.kind == TypeKind.object || t.kind == TypeKind.interface =>
      t.fields.values.where((f) => all || f.deprecationReason == null),
    (final SchemaType t, 'interfaces')
        when t.kind == TypeKind.object || t.kind == TypeKind.interface =>
      t.interfaces.map((name) => schema.types[name]),
    (final SchemaType t, 'possibleTypes') when t.isAbstract =>
      schema.possibleTypes(t),
    (final SchemaType t, 'enumValues') when t.kind == TypeKind.enumeration =>
      t.enumValues.values.where((v) => all || v.deprecationReason == null),
    (final SchemaType t, 'inputFields') when t.kind == TypeKind.inputObject =>
      t.inputFields.values.where((f) => all || f.deprecationReason == null),
    (final SchemaType t, 'isOneOf') when t.kind == TypeKind.inputObject =>
      t.isOneOf,
    (SchemaType(), _) => null,

    (final FieldDef f, 'name') => f.name,
    (final FieldDef f, 'description') => f.description,
    (final FieldDef f, 'args') => f.args.values.where(
      (a) => all || a.deprecationReason == null,
    ),
    (final FieldDef f, 'type') => _type(schema, f.type),
    (final FieldDef f, 'isDeprecated') => f.deprecationReason != null,
    (final FieldDef f, 'deprecationReason') => f.deprecationReason,

    (final InputDef i, 'name') => i.name,
    (final InputDef i, 'description') => i.description,
    (final InputDef i, 'type') => _type(schema, i.type),
    (final InputDef i, 'defaultValue') => switch (i.defaultValue) {
      final node? => printLiteral(node),
      null => null,
    },
    (final InputDef i, 'isDeprecated') => i.deprecationReason != null,
    (final InputDef i, 'deprecationReason') => i.deprecationReason,

    (final EnumValueDef v, 'name') => v.name,
    (final EnumValueDef v, 'description') => v.description,
    (final EnumValueDef v, 'isDeprecated') => v.deprecationReason != null,
    (final EnumValueDef v, 'deprecationReason') => v.deprecationReason,

    (final DirectiveDef d, 'name') => d.name,
    (final DirectiveDef d, 'description') => d.description,
    (final DirectiveDef d, 'isRepeatable') => d.repeatable,
    (final DirectiveDef d, 'locations') => d.locations,
    (final DirectiveDef d, 'args') => d.args.values.where(
      (a) => all || a.deprecationReason == null,
    ),
    (DirectiveDef(), 'isDeprecated') => false,
    _ => null,
  };
}

Object? _type(Schema schema, TypeRef ref) =>
    ref is NamedRef ? schema.types[ref.named] : ref;

/// Builds a schema from the JSON answer to an introspection query.
Schema readIntrospectionJson(String source, String name) {
  Object? json;
  try {
    json = jsonDecode(source);
  } on FormatException catch (e) {
    throw SchemaException('$name is not valid JSON: ${e.message}');
  }
  if (json is Map && json['data'] is Map) json = json['data'];
  final root = json is Map ? json['__schema'] : null;
  if (root is! Map) {
    throw SchemaException(
      '$name has no "__schema". Expected the result of an introspection '
      'query.',
    );
  }
  try {
    return Schema.build((schema) => _Reader(schema).read(root));
    // The casts below are the check: a missing part means an incomplete result.
    // ignore: avoid_catching_errors
  } on TypeError catch (e) {
    throw SchemaException(
      '$name is not a complete introspection result ($e). Use the standard '
      'introspection query, which asks for every field of every type.',
    );
  }
}

class _Reader {
  _Reader(this.schema);

  final Schema schema;
  final Map<String, ValueNode> _literals = {};

  void read(Map<Object?, Object?> root) {
    String? nameOf(Object? type) =>
        type is Map ? type['name'] as String? : null;
    schema
      ..description = root['description'] as String?
      ..queryTypeName = nameOf(root['queryType'])
      ..mutationTypeName = nameOf(root['mutationType'])
      ..subscriptionTypeName = nameOf(root['subscriptionType']);
    for (final raw in _maps(root['types'])) {
      final name = raw['name']! as String;
      if (!name.startsWith('__')) schema.types[name] = _type(raw, name);
    }
    for (final raw in _maps(root['directives'])) {
      final name = raw['name']! as String;
      schema.directives[name] = DirectiveDef(
        name,
        description: raw['description'] as String?,
        repeatable: raw['isRepeatable'] == true,
        locations: (raw['locations']! as List).cast<String>().toList(),
        args: _inputs(raw['args']),
      );
    }
  }

  SchemaType _type(Map<Object?, Object?> raw, String name) {
    final kind = TypeKind.values.where((k) => k.graphqlName == raw['kind']);
    if (kind.isEmpty) {
      throw SchemaException(
        'Type "$name" has an unknown kind "${raw['kind']}".',
      );
    }
    final type =
        SchemaType(
            name,
            kind.single,
            description: raw['description'] as String?,
          )
          ..specifiedByUrl = raw['specifiedByURL'] as String?
          ..isOneOf = raw['isOneOf'] == true;
    for (final field in _maps(raw['fields'])) {
      final fieldName = field['name']! as String;
      type.fields[fieldName] = FieldDef(
        fieldName,
        _ref(field['type']),
        args: _inputs(field['args']),
        description: field['description'] as String?,
        deprecationReason: _deprecation(field),
      );
    }
    type.inputFields.addAll(_inputs(raw['inputFields']));
    for (final value in _maps(raw['enumValues'])) {
      final valueName = value['name']! as String;
      type.enumValues[valueName] = EnumValueDef(
        valueName,
        description: value['description'] as String?,
        deprecationReason: _deprecation(value),
      );
    }
    type.interfaces.addAll(
      _maps(raw['interfaces']).map((i) => i['name']! as String),
    );
    if (type.kind == TypeKind.union) {
      type.members.addAll(
        _maps(raw['possibleTypes']).map((t) => t['name']! as String),
      );
    }
    return type;
  }

  static Iterable<Map<Object?, Object?>> _maps(Object? list) =>
      ((list ?? const <Object?>[]) as List).cast<Map<Object?, Object?>>();

  static String? _deprecation(Map<Object?, Object?> raw) =>
      raw['isDeprecated'] == true
      ? raw['deprecationReason'] as String? ?? 'No longer supported'
      : null;

  Map<String, InputDef> _inputs(Object? list) => {
    for (final raw in _maps(list))
      raw['name']! as String: InputDef(
        raw['name']! as String,
        _ref(raw['type']),
        description: raw['description'] as String?,
        defaultValue: _literal(raw['defaultValue'] as String?),
        deprecationReason: _deprecation(raw),
      ),
  };

  TypeRef _ref(Object? raw) {
    final map = raw! as Map<Object?, Object?>;
    return switch (map['kind']) {
      'NON_NULL' => NonNullRef(_ref(map['ofType'])),
      'LIST' => ListRef(_ref(map['ofType'])),
      _ => NamedRef(map['name']! as String),
    };
  }

  ValueNode? _literal(String? text) {
    if (text == null) return null;
    return _literals.putIfAbsent(text, () {
      try {
        final document = lang.parseString('query(\$v: T = $text) { f }');
        final operation =
            document.definitions.single as OperationDefinitionNode;
        return withoutSpans(
          operation.variableDefinitions.single.defaultValue!.value!,
        );
      } on SourceSpanException {
        throw SchemaException(
          'The default value "$text" is not valid GraphQL.',
        );
      }
    });
  }
}
