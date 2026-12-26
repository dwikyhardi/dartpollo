import 'package:test/test.dart';

import '../../generate_code.dart';

void main() {
  for (final name in [
    'hashCode',
    'noSuchMethod',
    'props',
    'runtimeType',
    'stringify',
    'toJson',
    'toString',
    'override',
  ]) {
    test('a field $name does not clash with the generated class', () async {
      final code = await generateCode(
        schema:
            '''
          type Query { o(i: I): O }
          type O { $name: Float }
          input I { $name: Float }
        ''',
        query:
            '''
          query Q(\$i: I, \$$name: Float) { o(i: \$i) { $name ...F } }
          fragment F on O { $name }
        ''',
      );
      final field = "@JsonKey(name: '$name') double? kw\$$name;";
      expect(declaration(code, r'Q$Query$O'), contains(field));
      expect(declaration(code, 'FMixin'), contains(field.split(') ').last));
      expect(declaration(code, 'I'), contains(field));
      expect(
        declaration(code, 'QArguments'),
        contains("@JsonKey(name: '$name') final double? kw\$$name;"),
      );
    });
  }

  test('a name that becomes the name of a member is escaped too', () async {
    final code = await generateCode(
      schema: 'type Query { to_json: Int }',
      query: 'query Q { to_json }',
    );
    expect(code, contains(r"@JsonKey(name: 'to_json') int? kw$toJson;"));
  });
}
