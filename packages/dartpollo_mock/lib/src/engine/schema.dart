import 'package:gql/ast.dart';
import 'package:gql/language.dart' as lang;
import 'package:source_span/source_span.dart';

import 'introspection.dart';
import 'introspection_sdl.dart';
import 'literals.dart';
import 'source.dart';

/// A schema that cannot be used, with a message written for the developer.
class SchemaException implements Exception {
  const SchemaException(this.message);

  final String message;

  @override
  String toString() => message;
}

enum TypeKind {
  scalar('SCALAR'),
  object('OBJECT'),
  interface('INTERFACE'),
  union('UNION'),
  enumeration('ENUM'),
  inputObject('INPUT_OBJECT');

  const TypeKind(this.graphqlName);

  final String graphqlName;
}

/// A use of a type: a name, optionally wrapped in lists and non-nulls.
sealed class TypeRef {
  const TypeRef();

  /// The innermost type name.
  String get named;

  bool get isNonNull => this is NonNullRef;

  TypeRef get nullable => switch (this) {
    NonNullRef(:final of) => of,
    _ => this,
  };

  bool get isList => nullable is ListRef;
}

final class NamedRef extends TypeRef {
  const NamedRef(this.named);

  @override
  final String named;

  @override
  bool operator ==(Object other) => other is NamedRef && other.named == named;

  @override
  int get hashCode => named.hashCode;

  @override
  String toString() => named;
}

final class ListRef extends TypeRef {
  const ListRef(this.of);

  final TypeRef of;

  @override
  String get named => of.named;

  @override
  bool operator ==(Object other) => other is ListRef && other.of == of;

  @override
  int get hashCode => Object.hash(1, of);

  @override
  String toString() => '[$of]';
}

final class NonNullRef extends TypeRef {
  const NonNullRef(this.of);

  final TypeRef of;

  @override
  String get named => of.named;

  @override
  bool operator ==(Object other) => other is NonNullRef && other.of == of;

  @override
  int get hashCode => Object.hash(2, of);

  @override
  String toString() => '$of!';
}

/// An argument or an input object field.
class InputDef {
  InputDef(
    this.name,
    this.type, {
    this.description,
    this.defaultValue,
    this.deprecationReason,
  });

  final String name;
  final TypeRef type;
  final String? description;
  final ValueNode? defaultValue;
  final String? deprecationReason;

  bool get isRequired => type.isNonNull && defaultValue == null;
}

class FieldDef {
  FieldDef(
    this.name,
    this.type, {
    this.args = const {},
    this.description,
    this.deprecationReason,
  });

  final String name;
  final TypeRef type;
  final Map<String, InputDef> args;
  final String? description;
  final String? deprecationReason;
}

class EnumValueDef {
  EnumValueDef(this.name, {this.description, this.deprecationReason});

  final String name;
  final String? description;
  final String? deprecationReason;
}

class DirectiveDef {
  DirectiveDef(
    this.name, {
    required this.locations,
    this.args = const {},
    this.description,
    this.repeatable = false,
  });

  final String name;
  final List<String> locations;
  final Map<String, InputDef> args;
  final String? description;
  final bool repeatable;
}

/// A named type. Only the members that belong to its [kind] are filled in.
class SchemaType {
  SchemaType(this.name, this.kind, {this.description});

  final String name;
  final TypeKind kind;
  String? description;
  String? specifiedByUrl;
  bool isOneOf = false;

  final Map<String, FieldDef> fields = {};
  final Map<String, InputDef> inputFields = {};
  final Map<String, EnumValueDef> enumValues = {};

  /// Implemented interface names.
  final Set<String> interfaces = {};

  /// Union member names.
  final Set<String> members = {};

  bool get isComposite =>
      kind == TypeKind.object ||
      kind == TypeKind.interface ||
      kind == TypeKind.union;

  bool get isAbstract => kind == TypeKind.interface || kind == TypeKind.union;

  bool get isLeaf => kind == TypeKind.scalar || kind == TypeKind.enumeration;

  bool get isInput => isLeaf || kind == TypeKind.inputObject;

  @override
  String toString() => name;
}

const builtInScalars = {'String', 'Int', 'Float', 'Boolean', 'ID'};

final List<String> _directiveLocations = [
  for (final location in DirectiveLocation.values)
    switch (location) {
      DirectiveLocation.enumDefinition => 'ENUM',
      _ =>
        location.name
            .replaceAllMapped(RegExp('[A-Z]'), (m) => '_${m[0]}')
            .toUpperCase(),
    },
];

/// A GraphQL schema in a compact form that keeps no syntax tree in memory.
class Schema {
  Schema._();

  /// Reads a schema from SDL or introspection JSON.
  factory Schema.parse(String source, {String name = 'schema'}) =>
      Schema.parseAll({name: source});

  /// Reads a schema split over several SDL files, or one introspection JSON
  /// file. Keys are the names shown in error messages.
  factory Schema.parseAll(Map<String, String> sources) {
    final json = sources.entries
        .where((e) => e.value.trimLeft().startsWith('{'))
        .toList();
    if (json.isNotEmpty) {
      if (sources.length > 1) {
        throw SchemaException(
          '${json.first.key} is introspection JSON, which holds a whole '
          'schema. Use it on its own.',
        );
      }
      return readIntrospectionJson(json.first.value, json.first.key);
    }
    final definitions = <DefinitionNode>[];
    for (final MapEntry(key: name, value: source) in sources.entries) {
      if (source.trim().isEmpty) throw SchemaException('$name is empty.');
      try {
        definitions.addAll(
          parseGraphQL(source, url: name).definitions,
        );
      } on SourceSpanException catch (e) {
        throw SchemaException(describeSpanError(e, name));
      }
    }
    return Schema._()
      .._readSdl(definitions)
      .._finish();
  }

  /// Used by the introspection JSON reader.
  factory Schema.build(void Function(Schema schema) fill) {
    final schema = Schema._();
    fill(schema);
    return schema.._finish();
  }

  final Map<String, SchemaType> types = {};
  final Map<String, DirectiveDef> directives = {};
  String? description;
  String? queryTypeName;
  String? mutationTypeName;
  String? subscriptionTypeName;

  final Map<String, List<SchemaType>> _possible = {};
  final Map<String, Set<String>> _possibleNames = {};

  SchemaType get queryType => types[queryTypeName]!;
  SchemaType? get mutationType => types[mutationTypeName];
  SchemaType? get subscriptionType => types[subscriptionTypeName];

  bool isRoot(String typeName) =>
      typeName == queryTypeName ||
      typeName == mutationTypeName ||
      typeName == subscriptionTypeName;

  /// The object types a composite type can be at runtime.
  List<SchemaType> possibleTypes(SchemaType type) => switch (type.kind) {
    TypeKind.object => [type],
    _ => _possible[type.name] ?? const [],
  };

  bool isPossible(SchemaType type, String objectName) =>
      type.name == objectName ||
      (_possibleNames[type.name]?.contains(objectName) ?? false);

  /// Whether [sub] can be used where [sup] is expected.
  bool isSubType(TypeRef sub, TypeRef sup) {
    if (sub == sup) return true;
    if (sup is NonNullRef) {
      return sub is NonNullRef && isSubType(sub.of, sup.of);
    }
    if (sub is NonNullRef) return isSubType(sub.of, sup);
    if (sup is ListRef) return sub is ListRef && isSubType(sub.of, sup.of);
    if (sub is ListRef) return false;
    final superType = types[sup.named];
    final subType = types[sub.named];
    if (superType == null || subType == null || !superType.isAbstract) {
      return false;
    }
    return isPossible(superType, subType.name) ||
        subType.interfaces.contains(superType.name);
  }

  /// The field [name] of [type], including the introspection entry points.
  FieldDef? fieldOf(SchemaType type, String name) {
    if (name == '__typename' && type.isComposite) return _typenameField;
    if (type.name == queryTypeName) {
      if (name == '__schema') return _schemaField;
      if (name == '__type') return _typeField;
    }
    return type.fields[name];
  }

  static final _typenameField = FieldDef(
    '__typename',
    const NonNullRef(NamedRef('String')),
  );
  static final _schemaField = FieldDef(
    '__schema',
    const NonNullRef(NamedRef('__Schema')),
  );
  static final _typeField = FieldDef(
    '__type',
    const NamedRef('__Type'),
    args: {'name': InputDef('name', const NonNullRef(NamedRef('String')))},
  );

  // --- SDL ------------------------------------------------------------------

  void _readSdl(List<DefinitionNode> definitions) {
    // Types first and extensions second, so file order does not matter.
    for (final node in definitions) {
      switch (node) {
        case SchemaDefinitionNode():
          description = node.description?.value;
          node.operationTypes.forEach(_readRoot);
        case DirectiveDefinitionNode():
          directives[node.name.value] = DirectiveDef(
            node.name.value,
            description: node.description?.value,
            repeatable: node.repeatable,
            args: _inputs(node.args),
            locations: [
              for (final location in node.locations)
                _directiveLocations[location.index],
            ],
          );
        case TypeDefinitionNode():
          final name = node.name.value;
          if (types.containsKey(name)) {
            throw SchemaException(
              '${_where(node.name)}There can be only one type named "$name".',
            );
          }
          if (name.startsWith('__')) {
            throw SchemaException(
              '${_where(node.name)}Name "$name" must not begin with "__", '
              'which is reserved by GraphQL introspection.',
            );
          }
          types[name] = _readType(node);
        case TypeSystemExtensionNode():
          break;
        default:
          throw const SchemaException(
            'The schema contains a query, mutation or fragment. Keep '
            'operations in separate files.',
          );
      }
    }
    for (final node in definitions) {
      switch (node) {
        case SchemaExtensionNode():
          node.operationTypes.forEach(_readRoot);
        case TypeExtensionNode():
          _readExtension(node);
        default:
          break;
      }
    }
    if (!definitions.any(
      (d) => d is SchemaDefinitionNode || d is SchemaExtensionNode,
    )) {
      queryTypeName = types.containsKey('Query') ? 'Query' : null;
      mutationTypeName = types.containsKey('Mutation') ? 'Mutation' : null;
      subscriptionTypeName = types.containsKey('Subscription')
          ? 'Subscription'
          : null;
    }
  }

  void _readRoot(OperationTypeDefinitionNode node) {
    final name = node.type.name.value;
    switch (node.operation) {
      case OperationType.query:
        queryTypeName = name;
      case OperationType.mutation:
        mutationTypeName = name;
      case OperationType.subscription:
        subscriptionTypeName = name;
    }
  }

  SchemaType _readType(TypeDefinitionNode node) {
    final kind = switch (node) {
      ScalarTypeDefinitionNode() => TypeKind.scalar,
      ObjectTypeDefinitionNode() => TypeKind.object,
      InterfaceTypeDefinitionNode() => TypeKind.interface,
      UnionTypeDefinitionNode() => TypeKind.union,
      EnumTypeDefinitionNode() => TypeKind.enumeration,
      _ => TypeKind.inputObject,
    };
    final type = SchemaType(
      node.name.value,
      kind,
      description: node.description?.value,
    );
    switch (node) {
      case ObjectTypeDefinitionNode():
        _addFields(type, node.fields, node.interfaces);
      case InterfaceTypeDefinitionNode():
        _addFields(type, node.fields, node.interfaces);
      case UnionTypeDefinitionNode():
        type.members.addAll(node.types.map((t) => t.name.value));
      case EnumTypeDefinitionNode():
        _addEnumValues(type, node.values);
      case InputObjectTypeDefinitionNode():
        _addInputFields(type, node.fields);
      default:
        break;
    }
    _readTypeDirectives(type, node.directives);
    return type;
  }

  void _readExtension(TypeExtensionNode node) {
    final name = node.name.value;
    final kind = switch (node) {
      ScalarTypeExtensionNode() => TypeKind.scalar,
      ObjectTypeExtensionNode() => TypeKind.object,
      InterfaceTypeExtensionNode() => TypeKind.interface,
      UnionTypeExtensionNode() => TypeKind.union,
      EnumTypeExtensionNode() => TypeKind.enumeration,
      _ => TypeKind.inputObject,
    };
    // Federated subgraphs write `extend type Query` without a base type.
    final type = types.putIfAbsent(name, () => SchemaType(name, kind));
    if (type.kind != kind) {
      throw SchemaException(
        '${_where(node.name)}Cannot extend "$name" as a different kind of '
        'type.',
      );
    }
    switch (node) {
      case ObjectTypeExtensionNode():
        _addFields(type, node.fields, node.interfaces);
      case InterfaceTypeExtensionNode():
        _addFields(type, node.fields, node.interfaces);
      case UnionTypeExtensionNode():
        type.members.addAll(node.types.map((t) => t.name.value));
      case EnumTypeExtensionNode():
        _addEnumValues(type, node.values);
      case InputObjectTypeExtensionNode():
        _addInputFields(type, node.fields);
      default:
        break;
    }
    _readTypeDirectives(type, node.directives);
  }

  void _readTypeDirectives(SchemaType type, List<DirectiveNode> nodes) {
    for (final node in nodes) {
      if (node.name.value == 'specifiedBy') {
        type.specifiedByUrl = _stringArgument(node, 'url');
      }
      if (node.name.value == 'oneOf') type.isOneOf = true;
    }
  }

  void _addFields(
    SchemaType type,
    List<FieldDefinitionNode> fields,
    List<NamedTypeNode> interfaces,
  ) {
    type.interfaces.addAll(interfaces.map((i) => i.name.value));
    for (final field in fields) {
      final name = field.name.value;
      if (type.fields.containsKey(name)) {
        throw SchemaException(
          '${_where(field.name)}Field "${type.name}.$name" can only be '
          'defined once.',
        );
      }
      type.fields[name] = FieldDef(
        name,
        readTypeNode(field.type),
        args: _inputs(field.args),
        description: field.description?.value,
        deprecationReason: _deprecation(field.directives),
      );
    }
  }

  void _addInputFields(SchemaType type, List<InputValueDefinitionNode> fields) {
    for (final MapEntry(:key, :value) in _inputs(fields).entries) {
      if (type.inputFields.containsKey(key)) {
        throw SchemaException(
          'Field "${type.name}.$key" can only be defined once.',
        );
      }
      type.inputFields[key] = value;
    }
  }

  void _addEnumValues(SchemaType type, List<EnumValueDefinitionNode> values) {
    for (final value in values) {
      final name = value.name.value;
      if (type.enumValues.containsKey(name)) {
        throw SchemaException(
          '${_where(value.name)}Enum value "${type.name}.$name" can only be '
          'defined once.',
        );
      }
      type.enumValues[name] = EnumValueDef(
        name,
        description: value.description?.value,
        deprecationReason: _deprecation(value.directives),
      );
    }
  }

  static Map<String, InputDef> _inputs(List<InputValueDefinitionNode> nodes) =>
      {
        for (final node in nodes)
          node.name.value: InputDef(
            node.name.value,
            readTypeNode(node.type),
            description: node.description?.value,
            defaultValue: switch (node.defaultValue) {
              final value? => withoutSpans(value),
              null => null,
            },
            deprecationReason: _deprecation(node.directives),
          ),
      };

  static String? _deprecation(List<DirectiveNode> directives) {
    for (final node in directives) {
      if (node.name.value == 'deprecated') {
        return _stringArgument(node, 'reason') ?? 'No longer supported';
      }
    }
    return null;
  }

  static String? _stringArgument(DirectiveNode node, String name) {
    for (final argument in node.arguments) {
      final value = argument.value;
      if (argument.name.value == name && value is StringValueNode) {
        return value.value;
      }
    }
    return null;
  }

  // --- Checks ---------------------------------------------------------------

  void _finish() {
    if (queryTypeName == null) {
      throw const SchemaException(
        'The schema has no query type. Add `type Query { ... }`, or name '
        'another type in `schema { query: ... }`.',
      );
    }
    for (final (operation, name) in [
      ('query', queryTypeName),
      ('mutation', mutationTypeName),
      ('subscription', subscriptionTypeName),
    ]) {
      if (name != null && types[name]?.kind != TypeKind.object) {
        throw SchemaException(
          'The $operation type "$name" is not an object type in this schema.',
        );
      }
    }

    final meta = _introspectionTypes;
    types.addAll({
      for (final type in meta.types.values)
        if (type.name.startsWith('__')) type.name: type,
    });
    for (final MapEntry(:key, :value) in meta.directives.entries) {
      directives.putIfAbsent(key, () => value);
    }

    // The specification leaves out built-in scalars that nothing uses.
    void useBuiltIn(TypeRef ref) {
      if (builtInScalars.contains(ref.named)) {
        types.putIfAbsent(ref.named, () => meta.types[ref.named]!);
      }
    }

    for (final type in types.values.toList()) {
      for (final field in type.fields.values) {
        useBuiltIn(field.type);
        field.args.values.map((a) => a.type).forEach(useBuiltIn);
      }
      type.inputFields.values.map((f) => f.type).forEach(useBuiltIn);
    }
    for (final directive in directives.values) {
      directive.args.values.map((a) => a.type).forEach(useBuiltIn);
    }

    final problems = <String>[];
    void check(String owner, TypeRef ref, {required bool input}) {
      final type = types[ref.named];
      if (type == null) {
        problems.add('Unknown type "${ref.named}", used by $owner.');
      } else if (input && !type.isInput) {
        problems.add('$owner must be an input type, but ${type.name} is not.');
      } else if (!input && type.kind == TypeKind.inputObject) {
        problems.add('$owner must be an output type, but ${type.name} is not.');
      }
    }

    for (final type in types.values) {
      if (type.name.startsWith('__')) continue;
      final hasFields =
          type.kind == TypeKind.object || type.kind == TypeKind.interface;
      if (hasFields && type.fields.isEmpty) {
        problems.add('Type ${type.name} must define one or more fields.');
      }
      for (final field in type.fields.values) {
        check('${type.name}.${field.name}', field.type, input: false);
        for (final arg in field.args.values) {
          check(
            '${type.name}.${field.name}(${arg.name}:)',
            arg.type,
            input: true,
          );
        }
      }
      for (final field in type.inputFields.values) {
        check('${type.name}.${field.name}', field.type, input: true);
      }
      for (final name in type.interfaces) {
        final interface = types[name];
        if (interface?.kind != TypeKind.interface) {
          problems.add(
            'Type ${type.name} implements "$name", which is not an interface '
            'in this schema.',
          );
          continue;
        }
        for (final field in interface!.fields.values) {
          if (!type.fields.containsKey(field.name)) {
            problems.add(
              'Interface field $name.${field.name} expected but '
              '${type.name} does not provide it.',
            );
          }
        }
      }
      for (final name in type.members) {
        if (types[name]?.kind != TypeKind.object) {
          problems.add(
            'Union ${type.name} includes "$name", which is not an object type '
            'in this schema.',
          );
        }
      }
      if (type.kind == TypeKind.enumeration && type.enumValues.isEmpty) {
        problems.add('Enum ${type.name} must define one or more values.');
      }
    }
    _checkInputDefaults(problems);
    if (problems.isNotEmpty) {
      const shown = 10;
      throw SchemaException(
        [
          ...problems.take(shown),
          if (problems.length > shown)
            '... and ${problems.length - shown} more problems.',
        ].join('\n'),
      );
    }

    for (final type in types.values) {
      if (type.kind == TypeKind.object) {
        for (final name in type.interfaces) {
          _possible.putIfAbsent(name, () => []).add(type);
        }
      } else if (type.kind == TypeKind.union) {
        _possible[type.name] = [for (final name in type.members) types[name]!];
      }
    }
    for (final MapEntry(:key, :value) in _possible.entries) {
      _possibleNames[key] = {for (final type in value) type.name};
    }
  }

  /// Adds input fields whose default uses the same default again, which would
  /// never end. Follows `graphql-js`.
  void _checkInputDefaults(List<String> problems) {
    final done = <String>{};
    final path = <String>[];

    void visit(SchemaType type, ValueNode value) {
      if (value is ListValueNode) {
        for (final item in value.values) {
          visit(type, item);
        }
      }
      if (value is! ObjectValueNode) return;
      final given = {for (final f in value.fields) f.name.value: f.value};
      for (final field in type.inputFields.values) {
        final inner = types[field.type.named];
        if (inner?.kind != TypeKind.inputObject) continue;
        if (given[field.name] case final value?) {
          visit(inner!, value);
          continue;
        }
        final value = field.defaultValue;
        if (value == null) continue;
        final name = '${type.name}.${field.name}';
        final start = path.indexOf(name);
        if (start >= 0) {
          final via = path.skip(start + 1).join(', ');
          problems.add(
            'Invalid circular reference. The default value of Input Object '
            'field $name references itself'
            '${via.isEmpty ? '' : ' via the default values of: $via'}.',
          );
        } else if (done.add(name)) {
          path.add(name);
          visit(inner!, value);
          path.removeLast();
        }
      }
    }

    for (final type in types.values) {
      if (type.kind == TypeKind.inputObject) {
        visit(type, const ObjectValueNode());
      }
    }
  }

  static final Schema _introspectionTypes = Schema._()
    .._readMeta(lang.parseString(introspectionSdl).definitions);

  void _readMeta(List<DefinitionNode> definitions) {
    for (final node in definitions) {
      if (node is DirectiveDefinitionNode) {
        _readSdl([node]);
      } else if (node is TypeDefinitionNode) {
        types[node.name.value] = _readType(node);
      }
    }
  }
}

TypeRef readTypeNode(TypeNode node) {
  final inner = switch (node) {
    ListTypeNode(:final type) => ListRef(readTypeNode(type)),
    NamedTypeNode(:final name) => NamedRef(name.value),
    _ => throw StateError('Unknown type node $node'),
  };
  return node.isNonNull ? NonNullRef(inner) : inner;
}

String _where(NameNode node) {
  final start = node.span?.start;
  return start == null
      ? ''
      : '${start.sourceUrl ?? 'schema'}:${start.line + 1}:${start.column + 1}: ';
}

/// `file:line:column: message` for a syntax error.
String describeSpanError(SourceSpanException e, String name) {
  final start = e.span?.start;
  final where = start == null
      ? name
      : '$name:${start.line + 1}:${start.column + 1}';
  return '$where: ${e.message}';
}
