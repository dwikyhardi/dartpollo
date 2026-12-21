import 'dart:convert';

import 'package:gql/ast.dart';

/// A copy of [node] that does not hold on to its source file.
ValueNode withoutSpans(ValueNode node) => switch (node) {
  StringValueNode() => StringValueNode(
    value: node.value,
    isBlock: node.isBlock,
  ),
  IntValueNode() => IntValueNode(value: node.value),
  FloatValueNode() => FloatValueNode(value: node.value),
  BooleanValueNode() => BooleanValueNode(value: node.value),
  EnumValueNode() => EnumValueNode(name: NameNode(value: node.name.value)),
  VariableNode() => VariableNode(name: NameNode(value: node.name.value)),
  ListValueNode() => ListValueNode(
    values: node.values.map(withoutSpans).toList(),
  ),
  ObjectValueNode() => ObjectValueNode(
    fields: [
      for (final field in node.fields)
        ObjectFieldNode(
          name: NameNode(value: field.name.value),
          value: withoutSpans(field.value),
        ),
    ],
  ),
  _ => const NullValueNode(),
};

/// Prints a literal on one line, the way `graphql-js` does for short values.
String printLiteral(ValueNode node) => switch (node) {
  VariableNode() => '\$${node.name.value}',
  IntValueNode(:final value) || FloatValueNode(:final value) => value,
  StringValueNode(:final value) => jsonEncode(value),
  BooleanValueNode(:final value) => '$value',
  EnumValueNode(:final name) => name.value,
  ListValueNode(:final values) => '[${values.map(printLiteral).join(', ')}]',
  ObjectValueNode(:final fields) =>
    '{ ${fields.map((f) => '${f.name.value}: ${printLiteral(f.value)}').join(', ')} }',
  _ => 'null',
};

/// Prints a runtime value for an error message, the way `graphql-js` does.
String inspect(Object? value, [int depth = 0]) {
  switch (value) {
    case String():
      return jsonEncode(value);
    case double() when value.isFinite && value == value.truncateToDouble():
      return value.toStringAsFixed(0);
    case List():
      if (value.isEmpty) return '[]';
      if (depth >= 2) return '[Array]';
      final rest = value.length - 10;
      return '[${[
        for (final item in value.take(10)) inspect(item, depth + 1),
        if (rest == 1) '... 1 more item',
        if (rest > 1) '... $rest more items',
      ].join(', ')}]';
    case Map():
      if (value.isEmpty) return '{}';
      if (depth >= 2) return '[Object]';
      return '{ ${value.entries.map((e) => '${e.key}: ${inspect(e.value, depth + 1)}').join(', ')} }';
    default:
      return '$value';
  }
}
