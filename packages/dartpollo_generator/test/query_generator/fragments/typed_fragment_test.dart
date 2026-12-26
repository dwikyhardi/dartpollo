import 'package:test/test.dart';

import '../../generate_code.dart';

const _schema = '''
  type Query { u: U node: Node a: A }
  interface Node { id: ID! owner: Owner }
  type Owner { name: String email: String }
  union U = A | B
  type A implements Node { id: ID! owner: Owner size: Int }
  type B implements Node { id: ID! owner: Owner kind: String }
''';

Future<String> _generate(String query, {bool appendTypeName = false}) =>
    generateCode(
      schema: _schema,
      query: query,
      mapping: {'append_type_name': appendTypeName},
    );

void main() {
  for (final (field, type) in [('u', 'U'), ('node', 'Node')]) {
    for (final appendTypeName in [false, true]) {
      test('a fragment on $type gives a class for each inline fragment, '
          'append_type_name: $appendTypeName', () async {
        final code = await _generate(
          '''
            query Q { $field { ...F } }
            fragment F on $type {
              ${appendTypeName ? '' : '__typename'}
              ... on A { size }
              ... on B { kind }
            }
          ''',
          appendTypeName: appendTypeName,
        );
        final name = 'Q\$Query\$$type';

        expect(code, isNot(contains('extends FMixin')));
        expect(declaration(code, 'FMixin'), contains(r'String? $$typename;'));
        expect(
          declaration(code, name),
          allOf(
            contains('with EquatableMixin,FMixin'),
            contains("case r'A':\n        return $name\$A.fromJson(json);"),
            contains("case r'B':\n        return $name\$B.fromJson(json);"),
          ),
        );
        expect(
          declaration(code, '$name\$A'),
          allOf(contains('extends $name '), contains('int? size;')),
        );
        expect(
          declaration(code, '$name\$B'),
          allOf(contains('extends $name '), contains('String? kind;')),
        );
        // The document still has the inline fragments in the fragment.
        expect(
          RegExp('InlineFragmentNode').allMatches(
            code.substring(code.indexOf('FragmentDefinitionNode')),
          ),
          hasLength(2),
        );
      });
    }
  }

  test('a fragment of only inline fragments needs no mixin', () async {
    final code = await _generate('''
      query Q { u { __typename ...F } }
      fragment F on U { ... on A { id } }
    ''');
    expect(code, isNot(contains('FMixin')));
    expect(declaration(code, r'Q$Query$U$A'), contains('late String id;'));
  });

  test('the fields for one type come together in one class', () async {
    final code = await _generate('''
      query Q { u { ...F ... on A { size owner { email } } } }
      fragment F on U { __typename ...G ... on A { owner { name } } }
      fragment G on U { ... on A { id owner { name } } ... on Node { id } }
    ''');
    final a = declaration(code, r'Q$Query$U$A');
    expect('late String id;'.allMatches(a), hasLength(1));
    expect(a, contains('int? size;'));
    expect(
      declaration(code, r'Q$Query$U$A$Owner'),
      allOf(contains('String? name;'), contains('String? email;')),
    );
    expect(declaration(code, r'Q$Query$U$Node'), contains('late String id;'));
  });

  test('a field of one type gets only the fields for that type', () async {
    final code = await _generate('''
      query Q { a { ...F } }
      fragment F on Node { id ... on A { size } ... on B { kind } }
    ''');
    final a = declaration(code, r'Q$Query$A');
    expect(a, allOf(contains('FMixin'), contains('int? size;')));
    expect(code, isNot(contains('String? kind;')));
  });
}
