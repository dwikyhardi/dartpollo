import 'dart:convert';

import '../api.dart';
import '../engine/schema.dart';

/// A settings file for [schemas] with the parts most projects need. Everything
/// that is not needed yet is a comment.
String starterYaml(MockApi api, List<String> schemas) {
  final out = StringBuffer('''
# Settings for dartpollo_mock. Every entry is optional.
# All options: https://dwikyhardi.github.io/dartpollo/mock-server/

schema: ${schemas.length == 1 ? _quote(schemas.single) : '[${schemas.map(_quote).join(', ')}]'}

# The same seed always gives the same data.
seed: 1
''');

  final missing = api.scalarsWithoutRule;
  if (missing.isEmpty) {
    out.write(r'''

# Values for custom scalars.
# scalars:
#   Money: {$pattern: "##.50"}
''');
  } else {
    out.write('''

# The meaning of these custom scalars is not clear from their names. Replace
# the examples with values your app understands.
scalars:
''');
    for (final name in missing) {
      out.writeln('  $name: {\$pattern: "????-####"}');
    }
  }

  final model = api.model;
  final types = [
    for (final type in api.schema.types.values)
      if (model.isEntity(type)) type,
  ];
  final type = types.firstOrNull;
  if (type != null) {
    final keyField = model.keyOf(type)!;
    final key = keyField.name;
    final isNumber = keyField.type.named == 'Int';
    final text = type.fields.values
        .where(
          (f) => f.name != key && f.type.named == 'String' && !f.type.isList,
        )
        .firstOrNull;
    out.write('''

# How many objects exist, and fixed values. In a value, {\$oneOf: [a, b]},
# {\$between: [1, 5]}, {\$pattern: "ab-##"} and {\$like: email} vary it.
# types:
#   $type:
#     count: ${model.countOf(type)}
''');
    if (text != null) {
      out.write('''
#     fields:
#       ${text.name}: {\$oneOf: ["First", "Second"]}
#     records:
#       - {$key: ${isNumber ? 42 : 'my-id'}, ${text.name}: "Always this"}
''');
    }
  }

  final unclear = [
    for (final plan in api.mutationPlans.values)
      if (!plan.isRecognised) plan,
  ];
  if (unclear.isNotEmpty) {
    out.write('''

# These mutations answer, but change nothing, because their effect is not
# clear. Set "action" to create, update, delete or none.
# mutations:
''');
    for (final plan in unclear.take(30)) {
      final returned = api.schema.types[plan.field.type.named]!;
      final example =
          returned.kind == TypeKind.object && model.isEntity(returned)
          ? '{action: update, type: $returned}'
          : '{action: none}';
      out.writeln('#   ${plan.field.name}: $example');
    }
    if (unclear.length > 30) {
      out.writeln(
        '#   # and ${unclear.length - 30} more, see the control page',
      );
    }
  }

  out.write('''

# Web apps on other addresses that may use the server. Pages on this computer
# are always allowed.
# server:
#   origins: [https://app.example.com]
#   lan: true  # Lets a phone on the same Wi-Fi reach the server.
#   allowedHosts: [shop.test]  # Names of your own for this computer.

# Slow, wrong or empty answers. The control page can switch them too.
# failures:
#   - {name: Slow network, delay: 2s, enabled: false}
#   - {operation: GetUser, error: "Something went wrong", chance: 0.2}
#   - {operation: GetUser, status: 503, enabled: false}
#   - {name: Empty lists, empty: true, enabled: false}
''');
  return out.toString();
}

// JSON strings are valid YAML, also with quotes and line breaks inside.
String _quote(String text) =>
    RegExp(r'^[A-Za-z0-9_./-]+$').hasMatch(text) ? text : jsonEncode(text);
