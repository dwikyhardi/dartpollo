import 'package:gql/ast.dart';

import '../file.dart';
import 'literals.dart';
import 'schema.dart';
import 'suggestions.dart';

/// Reports one problem with an input value, at [path] inside that value.
typedef OnInputError = void Function(String message, List<Object> path);

const _maxInt = 2147483647;
const _minInt = -2147483648;

/// The custom scalar for files, as the GraphQL multipart request spec names it.
const uploadScalar = 'Upload';

/// Marks a value that does not fit its type.
const Object invalid = _Invalid();

final class _Invalid {
  const _Invalid();
}

/// Checks and converts input values for one schema, following `graphql-js`.
class InputValues {
  InputValues(this.schema);

  final Schema schema;

  /// Converts a JSON [value]. Returns [invalid] after calling [onError].
  Object? fromJson(
    Object? value,
    TypeRef type,
    OnInputError onError, [
    List<Object> path = const [],
  ]) {
    if (type is NonNullRef) {
      if (value == null) {
        onError(
          'Expected value of non-null type "$type" not to be null.',
          path,
        );
        return invalid;
      }
      return fromJson(value, type.of, onError, path);
    }
    if (value == null) return null;
    if (type is ListRef) {
      if (value is! List) {
        final item = fromJson(value, type.of, onError, path);
        return identical(item, invalid) ? invalid : [item];
      }
      var valid = true;
      final items = <Object?>[];
      for (final (index, item) in value.indexed) {
        final converted = fromJson(item, type.of, onError, [...path, index]);
        if (identical(converted, invalid)) valid = false;
        items.add(converted);
      }
      return valid ? items : invalid;
    }
    final named = schema.types[type.named]!;
    if (named.kind == TypeKind.inputObject) {
      if (value is! Map) {
        onError(
          'Expected value of type "$type" to be an object, found: '
          '${inspect(value)}.',
          path,
        );
        return invalid;
      }
      var valid = true;
      final result = <String, Object?>{};
      for (final field in named.inputFields.values) {
        if (!value.containsKey(field.name)) {
          if (field.isRequired) {
            valid = false;
            onError(
              'Expected value of type "$type" to include required field '
              '"${field.name}", found: ${inspect(value)}.',
              path,
            );
          } else if (field.defaultValue != null) {
            result[field.name] = defaultOf(field);
          }
          continue;
        }
        final converted = fromJson(value[field.name], field.type, onError, [
          ...path,
          field.name,
        ]);
        if (identical(converted, invalid)) valid = false;
        result[field.name] = converted;
      }
      for (final key in value.keys) {
        if (!named.inputFields.containsKey(key)) {
          valid = false;
          onError(
            _unknownField(type, named, '$key', inspect(value)),
            path,
          );
        }
      }
      if (named.isOneOf) {
        if (value.length != 1) {
          valid = false;
          onError(_oneOf(type), path);
        } else if (value.values.first == null) {
          valid = false;
          onError(_oneOf(type), [...path, '${value.keys.first}']);
        }
      }
      return valid ? result : invalid;
    }
    final error = _leafJsonError(named, value);
    if (error != null) {
      onError(error, path);
      return invalid;
    }
    return _leafFromJson(named, value);
  }

  /// Converts a literal. [variables] is null while validating a document,
  /// when variables are skipped because their values are not known yet.
  Object? fromLiteral(
    ValueNode node,
    TypeRef type,
    Map<String, Object?>? variables,
    OnInputError onError, [
    List<Object> path = const [],
  ]) {
    if (node is VariableNode) {
      if (variables == null) return null;
      final name = node.name.value;
      final value = variables[name];
      if (value == null && type is NonNullRef) {
        onError(
          variables.containsKey(name)
              ? 'Expected variable "\$$name" provided to non-null type "$type" '
                    'not to be null.'
              : 'Expected variable "\$$name" provided to type "$type" to '
                    'provide a runtime value.',
          path,
        );
        return invalid;
      }
      return value;
    }
    if (type is NonNullRef) {
      if (node is NullValueNode) {
        onError(
          'Expected value of non-null type "$type" not to be null.',
          path,
        );
        return invalid;
      }
      return fromLiteral(node, type.of, variables, onError, path);
    }
    if (node is NullValueNode) return null;
    if (type is ListRef) {
      if (node is! ListValueNode) {
        final item = fromLiteral(node, type.of, variables, onError, path);
        return identical(item, invalid) ? invalid : [item];
      }
      var valid = true;
      final items = <Object?>[];
      for (final (index, item) in node.values.indexed) {
        final converted = fromLiteral(item, type.of, variables, onError, [
          ...path,
          index,
        ]);
        if (identical(converted, invalid)) valid = false;
        items.add(converted);
      }
      return valid ? items : invalid;
    }
    final named = schema.types[type.named]!;
    if (named.kind == TypeKind.inputObject) {
      if (node is! ObjectValueNode) {
        onError(
          'Expected value of type "$type" to be an object, found: '
          '${printLiteral(node)}.',
          path,
        );
        return invalid;
      }
      return _objectFromLiteral(node, type, named, variables, onError, path);
    }
    final error = _leafLiteralError(named, node);
    if (error != null) {
      onError(error, path);
      return invalid;
    }
    return _leafFromLiteral(named, node, variables);
  }

  Object? _objectFromLiteral(
    ObjectValueNode node,
    TypeRef type,
    SchemaType named,
    Map<String, Object?>? variables,
    OnInputError onError,
    List<Object> path,
  ) {
    var valid = true;
    final given = {for (final f in node.fields) f.name.value: f.value};
    final result = <String, Object?>{};
    for (final field in named.inputFields.values) {
      final value = given[field.name];
      if (value == null) {
        if (field.isRequired) {
          valid = false;
          onError(
            'Expected value of type "$type" to include required field '
            '"${field.name}", found: ${printLiteral(node)}.',
            path,
          );
        } else if (field.defaultValue != null) {
          result[field.name] = defaultOf(field);
        }
        continue;
      }
      if (value is VariableNode && variables != null) {
        final name = value.name.value;
        if (named.isOneOf && variables[name] == null) {
          valid = false;
          onError(
            'Expected variable "\$$name" provided to field "${field.name}" for '
            'OneOf Input Object type "$type" '
            '${variables.containsKey(name) ? 'not to be null' : 'to provide a runtime value'}.',
            path,
          );
          continue;
        }
        if (!variables.containsKey(name) && !field.isRequired) {
          if (field.defaultValue != null) result[field.name] = defaultOf(field);
          continue;
        }
      }
      final converted = fromLiteral(value, field.type, variables, onError, [
        ...path,
        field.name,
      ]);
      if (identical(converted, invalid)) valid = false;
      result[field.name] = converted;
    }
    for (final name in given.keys) {
      if (!named.inputFields.containsKey(name)) {
        valid = false;
        onError(_unknownField(type, named, name, printLiteral(node)), path);
      }
    }
    if (named.isOneOf) {
      final known = [
        for (final f in node.fields)
          if (named.inputFields.containsKey(f.name.value)) f,
      ];
      if (known.length != 1) {
        valid = false;
        onError(_oneOf(type), path);
      } else if (known.single.value is NullValueNode) {
        valid = false;
        onError(_oneOf(type), [...path, known.single.name.value]);
      }
    }
    return valid ? result : invalid;
  }

  /// The default of an argument or input field. Schema defaults that do not
  /// fit their type are used as written.
  Object? defaultOf(InputDef input) {
    final node = input.defaultValue;
    if (node == null) return null;
    final value = fromLiteral(node, input.type, const {}, (_, _) {});
    return identical(value, invalid) ? untyped(node, const {}) : value;
  }

  static String _unknownField(
    TypeRef type,
    SchemaType named,
    String name,
    String found,
  ) {
    final hint = didYouMean(suggest(name, named.inputFields.keys));
    return 'Expected value of type "$type" not to include unknown field '
        '"$name"${hint.isEmpty ? ', found' : '.$hint Found'}: $found.';
  }

  static String _oneOf(TypeRef type) =>
      'Within OneOf Input Object type "$type", exactly one field must be '
      'specified, and the value for that field must be non-null.';

  static String? _enumError(SchemaType type, String name) =>
      type.enumValues.containsKey(name)
      ? null
      : 'Value "$name" does not exist in "${type.name}" enum.'
            '${didYouMean(suggest(name, type.enumValues.keys), 'the enum value')}';

  static String? _leafJsonError(SchemaType type, Object value) {
    if (type.kind == TypeKind.enumeration) {
      if (value is String) return _enumError(type, value);
      final text = inspect(value);
      return 'Enum "${type.name}" cannot represent non-string value: $text.'
          '${didYouMean(suggest(text, type.enumValues.keys), 'the enum value')}';
    }
    switch (type.name) {
      case 'Int':
        if (value is! num || !_isWhole(value)) {
          return 'Int cannot represent non-integer value: ${inspect(value)}';
        }
        if (value > _maxInt || value < _minInt) {
          return 'Int cannot represent non 32-bit signed integer value: '
              '${inspect(value)}';
        }
      case 'Float':
        if (value is! num) {
          return 'Float cannot represent non numeric value: ${inspect(value)}';
        }
      case 'String':
        if (value is! String) {
          return 'String cannot represent a non string value: '
              '${inspect(value)}';
        }
      case 'Boolean':
        if (value is! bool) {
          return 'Boolean cannot represent a non boolean value: '
              '${inspect(value)}';
        }
      case 'ID':
        if (value is! String && !(value is num && _isWhole(value))) {
          return 'ID cannot represent value: ${inspect(value)}';
        }
      case uploadScalar:
        if (value is! MockFile) {
          return 'Upload cannot represent a value that is not a file: '
              '${inspect(value)}. Send files as multipart/form-data.';
        }
    }
    return null;
  }

  static Object? _leafFromJson(SchemaType type, Object value) =>
      switch (type.name) {
        'Int' => (value as num).toInt(),
        'ID' => value is num ? inspect(value) : value,
        _ => value,
      };

  static String? _leafLiteralError(SchemaType type, ValueNode node) {
    final text = printLiteral(node);
    if (type.kind == TypeKind.enumeration) {
      return node is EnumValueNode
          ? _enumError(type, text)
          : 'Enum "${type.name}" cannot represent non-enum value: $text.'
                '${didYouMean(suggest(text, type.enumValues.keys), 'the enum value')}';
    }
    switch (type.name) {
      case 'Int':
        if (node is! IntValueNode) {
          return 'Int cannot represent non-integer value: $text';
        }
        final value = num.parse(node.value);
        if (value > _maxInt || value < _minInt) {
          return 'Int cannot represent non 32-bit signed integer value: $text';
        }
      case 'Float':
        if (node is! IntValueNode && node is! FloatValueNode) {
          return 'Float cannot represent non numeric value: $text';
        }
      case 'String':
        if (node is! StringValueNode) {
          return 'String cannot represent a non string value: $text';
        }
      case 'Boolean':
        if (node is! BooleanValueNode) {
          return 'Boolean cannot represent a non boolean value: $text';
        }
      case 'ID':
        if (node is! StringValueNode && node is! IntValueNode) {
          return 'ID cannot represent a non-string and non-integer value: '
              '$text';
        }
      case uploadScalar:
        return 'Upload cannot represent a value that is not a file: $text. '
            'Use a variable.';
    }
    return null;
  }

  static Object? _leafFromLiteral(
    SchemaType type,
    ValueNode node,
    Map<String, Object?>? variables,
  ) => switch ((type.name, node)) {
    ('ID', IntValueNode(:final value)) => value,
    ('Float', IntValueNode(:final value)) => double.parse(value),
    _ => untyped(node, variables ?? const {}),
  };

  /// Converts a literal without a type, as custom scalars do.
  static Object? untyped(
    ValueNode node,
    Map<String, Object?> variables,
  ) => switch (node) {
    VariableNode(:final name) => variables[name.value],
    IntValueNode(:final value) => int.tryParse(value) ?? double.parse(value),
    FloatValueNode(:final value) => double.parse(value),
    StringValueNode(:final value) => value,
    BooleanValueNode(:final value) => value,
    EnumValueNode(:final name) => name.value,
    ListValueNode(:final values) => [
      for (final value in values) untyped(value, variables),
    ],
    ObjectValueNode(:final fields) => {
      for (final ObjectFieldNode(:name, :value) in fields)
        if (value is! VariableNode || variables.containsKey(value.name.value))
          name.value: untyped(value, variables),
    },
    _ => null,
  };
}

bool _isWhole(num value) =>
    value is int || (value.isFinite && value == value.truncateToDouble());

/// Converts a resolved value for the response. Throws a message string when it
/// does not fit [type].
Object coerceOutput(SchemaType type, Object value) {
  if (type.kind == TypeKind.enumeration) {
    if (value is String && type.enumValues.containsKey(value)) return value;
    throw OutputError(
      'Enum "${type.name}" cannot represent value: ${inspect(value)}',
    );
  }
  switch (type.name) {
    case 'Int':
      final number = switch (value) {
        num() => value,
        bool() => value ? 1 : 0,
        String() => num.tryParse(value.trim()),
        _ => null,
      };
      if (number == null || !_isWhole(number)) {
        throw OutputError(
          'Int cannot represent non-integer value: ${inspect(value)}',
        );
      }
      if (number > _maxInt || number < _minInt) {
        throw OutputError(
          'Int cannot represent non 32-bit signed integer value: '
          '${inspect(value)}',
        );
      }
      return number.toInt();
    case 'Float':
      final number = switch (value) {
        num() => value,
        bool() => value ? 1 : 0,
        String() => num.tryParse(value.trim()),
        _ => null,
      };
      if (number == null || !number.isFinite) {
        throw OutputError(
          'Float cannot represent non numeric value: ${inspect(value)}',
        );
      }
      return number;
    case 'String':
      return switch (value) {
        String() => value,
        bool() => '$value',
        num() when value.isFinite => inspect(value),
        _ => throw OutputError(
          'String cannot represent value: ${inspect(value)}',
        ),
      };
    case 'Boolean':
      return switch (value) {
        bool() => value,
        num() when value.isFinite => value != 0,
        _ => throw OutputError(
          'Boolean cannot represent a non boolean value: ${inspect(value)}',
        ),
      };
    case 'ID':
      return switch (value) {
        String() => value,
        num() when _isWhole(value) => inspect(value),
        _ => throw OutputError('ID cannot represent value: ${inspect(value)}'),
      };
    default:
      return value;
  }
}

/// A resolved value that does not fit its field.
class OutputError implements Exception {
  const OutputError(this.message);

  final String message;

  @override
  String toString() => message;
}
