import 'package:test/test.dart';

import '../generate_code.dart';

const _schema = '''
  type Query { u: U n: N }
  interface N { kind: String! }
  union U = A | B
  type A implements N { kind: String! x: Int }
  type B implements N { kind: String! }
''';

void main() {
  group('an alias of the type name', () {
    test('is a field of its own', () async {
      final code = await generateCode(
        schema: _schema,
        query: 'query Q { kind: __typename new: __typename }',
      );
      final result = declaration(code, r'Q$Query');
      expect(result, contains('String? kind;'));
      expect(result, contains(r"@JsonKey(name: 'new') String? kw$new;"));
      expect(result, isNot(contains(r'$$typename')));
    });

    for (final (place, query) in [
      ('the query', 'query Q { u { t: __typename ... on A { x } } }'),
      (
        'a named fragment',
        'query Q { u { ...F } } fragment F on U { t: __typename ... on A { x } }',
      ),
    ]) {
      test('in $place chooses the class of a union', () async {
        final union = declaration(
          await generateCode(schema: _schema, query: query),
          r'Q$Query$U',
        );
        expect(union, contains("switch (json['t'].toString())"));
        expect(union, contains('switch (t)'));
      });
    }

    test('does not choose the class when the type name is there too', () async {
      final union = declaration(
        await generateCode(
          schema: _schema,
          query: 'query Q { u { t: __typename __typename ... on A { x } } }',
        ),
        r'Q$Query$U',
      );
      expect(union, contains("switch (json['__typename'].toString())"));
      expect(union, contains(r'switch ($$typename)'));
      expect(union, contains('String? t;'));
    });
  });

  for (final (field, type) in [('u', 'U'), ('n', 'N')]) {
    test('type_name_field chooses the class of $type', () async {
      final code = await generateCode(
        schema: _schema,
        query: 'query Q { $field { kind ... on A { x } } }',
        mapping: {'type_name_field': 'kind'},
      );
      final result = declaration(code, 'Q\$Query\$$type');
      expect(result, contains("switch (json['kind'].toString())"));
      expect(result, contains('switch (kind)'));
    });
  }
}
