import 'package:test/test.dart';

import '../../generate_code.dart';

/// The Dart name of each value of an enum with [values], by its JSON value.
Future<List<(String, String)>> _names(String values) async {
  final code = await generateCode(
    schema: 'type Query { e: E } enum E { $values }',
    query: 'query Q { e }',
  );
  return [
    for (final match in RegExp(
      r"@JsonValue\('(\w+)'\)([\w$]+),",
    ).allMatches(code))
      (match[1]!, match[2]!),
  ];
}

void main() {
  test('a value with the name of an enum member gets a prefix', () async {
    for (final (value, name) in [
      ('INDEX', r'kw$index'),
      ('VALUES', r'kw$values'),
      ('HASH_CODE', r'kw$hashCode'),
      ('RUNTIME_TYPE', r'kw$runtimeType'),
      ('TO_STRING', r'kw$toString'),
      ('NO_SUCH_METHOD', r'kw$noSuchMethod'),
    ]) {
      expect(await _names(value), [(value, name), ('UNKNOWN', 'unknown')]);
    }
  });

  test('values with the same name in camel case keep their case', () async {
    expect(await _names('foo_bar FOO_BAR fooBar OTHER'), [
      ('foo_bar', 'foo_bar'),
      ('FOO_BAR', 'FOO_BAR'),
      ('fooBar', 'fooBar'),
      ('OTHER', 'other'),
      ('UNKNOWN', 'unknown'),
    ]);
  });

  test('a value of the schema can be the unknown value', () async {
    expect(await _names('A UNKNOWN @deprecated'), [
      ('A', 'a'),
      ('UNKNOWN', 'unknown'),
    ]);
    expect(await _names('unknown'), [('unknown', 'unknown')]);
    expect(await _names('unknown UNKNOWN'), [
      ('unknown', 'unknown'),
      ('UNKNOWN', 'UNKNOWN'),
    ]);
    expect(await _names('Unknown UNKNOWN'), [
      ('Unknown', 'Unknown'),
      ('UNKNOWN', 'unknown'),
    ]);
  });
}
