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

/// How many characters of a value an error message shows. Every message of a
/// request can show the same large value, so each one must stay small.
const maxPrinted = 500;

/// Stops printing once more than [maxPrinted] characters are written.
class _Full implements Exception {
  const _Full();
}

/// Writes text, and stops after [maxPrinted] characters unless it is [whole].
class _Writer {
  _Writer({required this.whole});

  final bool whole;
  final StringBuffer _out = StringBuffer();

  static String print(void Function(_Writer out) write, {bool whole = false}) {
    final out = _Writer(whole: whole);
    try {
      write(out);
      return out._out.toString();
    } on _Full {
      return '${out._out.toString().substring(0, maxPrinted)}...';
    }
  }

  void add(String text) {
    if (whole) return _out.write(text);
    _out.write(
      text.length > maxPrinted ? text.substring(0, maxPrinted + 1) : text,
    );
    if (_out.length > maxPrinted) throw const _Full();
  }

  /// [text] as JSON, without encoding more of it than can be shown.
  void quote(String text) => add(
    jsonEncode(
      whole || text.length <= maxPrinted
          ? text
          : text.substring(0, maxPrinted + 1),
    ),
  );
}

/// Prints a literal on one line, the way `graphql-js` does. A long value is
/// cut after [maxPrinted] characters, unless it is printed [whole].
String printLiteral(ValueNode node, {bool whole = false}) =>
    _Writer.print((out) => _literal(node, out), whole: whole);

void _literal(ValueNode node, _Writer out) {
  switch (node) {
    case ListValueNode(:final values):
      out.add('[');
      for (final (index, value) in values.indexed) {
        if (index > 0) out.add(', ');
        _literal(value, out);
      }
      out.add(']');
    case ObjectValueNode(:final fields):
      out.add('{ ');
      for (final (index, field) in fields.indexed) {
        out.add('${index > 0 ? ', ' : ''}${field.name.value}: ');
        _literal(field.value, out);
      }
      out.add(' }');
    case StringValueNode(:final value):
      out.quote(value);
    default:
      out.add(switch (node) {
        VariableNode() => '\$${node.name.value}',
        IntValueNode(:final value) || FloatValueNode(:final value) => value,
        BooleanValueNode(:final value) => '$value',
        EnumValueNode(:final name) => name.value,
        _ => 'null',
      });
  }
}

/// Prints a runtime value for an error message, the way `graphql-js` does. A
/// long value is cut after [maxPrinted] characters.
String inspect(Object? value) =>
    _Writer.print((out) => _inspect(value, out, 0));

void _inspect(Object? value, _Writer out, int depth) {
  switch (value) {
    case String():
      out.quote(value);
    case double() when value.isFinite && value == value.truncateToDouble():
      out.add(value.toStringAsFixed(0));
    case List() when value.isEmpty:
      out.add('[]');
    case List() when depth >= 2:
      out.add('[Array]');
    case List():
      out.add('[');
      for (final (index, item) in value.take(10).indexed) {
        if (index > 0) out.add(', ');
        _inspect(item, out, depth + 1);
      }
      final rest = value.length - 10;
      if (rest > 0) out.add(', ... $rest more item${rest == 1 ? '' : 's'}');
      out.add(']');
    case Map() when value.isEmpty:
      out.add('{}');
    case Map() when depth >= 2:
      out.add('[Object]');
    case Map():
      out.add('{ ');
      for (final (index, entry) in value.entries.indexed) {
        out.add('${index > 0 ? ', ' : ''}${entry.key}: ');
        _inspect(entry.value, out, depth + 1);
      }
      out.add(' }');
    default:
      out.add('$value');
  }
}
