import 'package:test/test.dart';

import '../../generate_code.dart';

const _schema = '''
  type Query { u: U node: Node a: A user: User }
  interface Entity { id: ID! }
  interface Node implements Entity { id: ID! owner: Owner }
  type Owner { name: String! email: String! }
  union U = A | B | C
  type A implements Node & Entity { id: ID! owner: Owner size: Int! }
  type B implements Node & Entity { id: ID! owner: Owner kind: String }
  type C { id: ID! }
  type User { id: ID! name: String! owner: Owner }
''';

Future<String> _generate(String query) =>
    generateCode(schema: _schema, query: query);

void main() {
  group('the fields join the class of the field for an inline fragment', () {
    for (final (name, query) in [
      ('without a type', 'query Q { user { id ... { name } } }'),
      ('on the same type', 'query Q { user { id ... on User { name } } }'),
      (
        'on the same type twice',
        'query Q { user { id ... on User { id ... { name } } } }',
      ),
    ]) {
      test(name, () async {
        final user = declaration(await _generate(query), r'Q$Query$User');
        expect(user, contains('late String name;'));
        expect('late String id;'.allMatches(user), hasLength(1));
      });
    }

    test('on an interface of the type', () async {
      final code = await _generate('query Q { a { size ... on Node { id } } }');
      expect(declaration(code, r'Q$Query$A'), contains('late String id;'));
      expect(code, isNot(contains(r'Q$Query$A$Node')));
    });

    test('on the interface itself, beside one on an object type', () async {
      final code = await _generate('''
        query Q {
          node { __typename ... on Node { id } ... on A { size } }
        }
      ''');
      expect(
        declaration(code, r'Q$Query$Node'),
        allOf(
          contains('late String id;'),
          contains("case r'A':"),
          isNot(contains("case r'Node':")),
        ),
      );
      expect(code, isNot(contains(r'Q$Query$Node$Node')));
    });

    test('in a named fragment', () async {
      final code = await _generate('''
        query Q { user { ...F } }
        fragment F on User { id ... on User { name } }
      ''');
      expect(declaration(code, 'FMixin'), contains('late String name;'));
    });

    test('and are merged with the same field outside it', () async {
      final code = await _generate('''
        query Q {
          user { owner { name } ... on User { owner { email } } }
        }
      ''');
      expect(
        declaration(code, r'Q$Query$User$Owner'),
        allOf(contains('String name;'), contains('String email;')),
      );
    });
  });

  test('an inline fragment on an interface applies to each object type '
      'of a union', () async {
    final code = await _generate('''
      query Q { u { __typename ... on Node { id } ... on A { size } } }
    ''');
    final union = declaration(code, r'Q$Query$U');
    expect(union, allOf(contains("case r'A':"), contains("case r'B':")));
    expect(union, isNot(contains("case r'Node':")));
    expect(union, isNot(contains("case r'C':")));
    expect(
      declaration(code, r'Q$Query$U$A'),
      allOf(contains('late String id;'), contains('late int size;')),
    );
    expect(declaration(code, r'Q$Query$U$Node'), contains('late String id;'));
  });

  test('the types that get only the fields of one interface share a class, '
      'also types that extend adds', () async {
    final code = await generateCode(
      schema: '''
        type Query { u: U }
        interface Node { id: ID! }
        union U = A | B
        type A implements Node { id: ID! }
        type B { id: ID! size: Int }
        type C implements Node { id: ID! kind: String }
        extend type B implements Node
        extend union U = C
      ''',
      query: '''
        query Q {
          u { __typename ... on Node { id } ... on C { kind } }
        }
      ''',
    );
    final union = declaration(code, r'Q$Query$U');
    expect(
      union,
      matches(
        r"case r'A':\s+case r'B':\s+return Q\$Query\$U\$Node\.fromJson\(json\);",
      ),
    );
    expect(union, contains(r'return Q$Query$U$C.fromJson(json);'));
    expect(declaration(code, r'Q$Query$U$Node'), contains('late String id;'));
    expect(declaration(code, r'Q$Query$U$C'), contains('String? kind;'));
    expect(code, isNot(contains(r'Q$Query$U$A')));
  });

  group('they do not share a class when a field needs its name', () {
    const schema = '''
      type Query { file: Entry node: Node }
      interface Node { id: ID! }
      interface Page_Node { id: ID! }
      interface Entry { parent: Node node: A }
      type A implements Entry & Node & Page_Node { id: ID! parent: Node node: A }
      type B implements Entry { parent: Node node: A }
    ''';
    for (final (naming, query, name) in [
      (
        'pathedWithTypes',
        '{ file { __typename parent { id } ... on Node { id } } }',
        r'Q$Query$Entry$A',
      ),
      (
        'pathedWithFields',
        '{ file { __typename node { id } ... on Node { id } } }',
        r'Q$Query$File$A',
      ),
      (
        'pathedWithFields',
        '{ file { __typename pageNode: node { id } ... on Page_Node { id } } }',
        r'Q$Query$File$A',
      ),
      (
        'simple',
        '{ node { id } file { __typename ... on Node { id } } }',
        'A',
      ),
    ]) {
      test('$naming $query', () async {
        final code = await generateCode(
          schema: schema,
          query: 'query Q $query',
          mapping: {'naming_scheme': naming},
        );
        expect(declaration(code, name), contains('late String id;'));
      });
    }
  });

  test('they do not share a class with a field that has another type '
      'in the interface', () async {
    final code = await generateCode(
      schema: '''
        type Query { file: Entry }
        interface Entry { size: Int! }
        interface Node { size: Int }
        type A implements Entry & Node { size: Int! }
        type B implements Entry { size: Int! }
      ''',
      query: 'query Q { file { __typename size ... on Node { size } } }',
    );
    expect(declaration(code, r'Q$Query$Entry$A'), contains('late int size;'));
    expect(code, isNot(contains('int? size;')));
  });

  group('they do not share a class with a field that the interface lacks', () {
    for (final (query, field) in [
      (
        r'''
          query Q($x: Boolean!) {
            u { __typename ... on Node @include(if: $x) { id ...F } }
          }
          fragment F on A { tag }
        ''',
        'String? tag;',
      ),
      (
        '''
          query Q { u { __typename ... on Node { id ...F ...G } } }
          fragment F on A { owner { id } }
          fragment G on A { owner { tag } }
        ''',
        r'Q$Query$U$A$A? owner;',
      ),
    ]) {
      test(field, () async {
        final code = await generateCode(
          schema: '''
            type Query { u: U }
            interface Node { id: ID }
            type A implements Node { id: ID tag: String owner: A }
            type B { x: Int }
            union U = A | B
          ''',
          query: query,
        );
        expect(
          declaration(code, r'Q$Query$U$A'),
          allOf(contains('String? id;'), contains(field)),
        );
      });
    }
  });

  group('extend adds', () {
    const schema = '''
      extend type Query { user: User }
      type Query { node: Node u: U }
      type User { id: ID! }
      extend type User { name: String }
      interface Base { id: ID! }
      interface Node { size: Int }
      extend interface Node implements Base { id: ID! }
      union U = A | B
      type A implements Node & Base { id: ID! size: Int }
      type B { x: Int }
    ''';
    for (final (query, name, field) in [
      ('{ user { name } }', r'Q$Query$User', 'String? name;'),
      ('{ node { ... on Base { id } } }', r'Q$Query$Node', 'late String id;'),
      (
        '{ u { __typename ... on Node { id } } }',
        r'Q$Query$U$Node',
        'late String id;',
      ),
    ]) {
      test('the field in $query', () async {
        final code = await generateCode(
          schema: schema,
          query: 'query Q $query',
        );
        expect(declaration(code, name), contains(field));
      });
    }
  });

  group('a field that @include or @skip can leave out is nullable', () {
    test('in the class of the field', () async {
      final code = await _generate(r'''
        query Q($x: Boolean!) {
          user {
            id
            ... on User @include(if: $x) { id name }
          }
        }
      ''');
      expect(
        declaration(code, r'Q$Query$User'),
        allOf(contains('late String id;'), contains('String? name;')),
      );
    });

    test('from a named fragment', () async {
      final code = await _generate(r'''
        query Q($x: Boolean!) { user { id ... @skip(if: $x) { ...F } } }
        fragment F on User { name }
      ''');
      final user = declaration(code, r'Q$Query$User');
      expect(user, contains('String? name;'));
      expect(user, isNot(contains('FMixin')));
    });

    test('in the class of an object type', () async {
      final code = await _generate(r'''
        query Q($x: Boolean!) {
          u { __typename ... on Node @include(if: $x) { id } ... on A { size } }
        }
      ''');
      expect(
        declaration(code, r'Q$Query$U$A'),
        allOf(contains('String? id;'), contains('late int size;')),
      );
    });

    test('unless the class that it extends has the field', () async {
      final code = await _generate(r'''
        query Q($x: Boolean!) {
          node {
            __typename
            id
            ... on A @include(if: $x) { id size }
            ... on A { owner { name } }
          }
        }
      ''');
      expect(
        declaration(code, r'Q$Query$Node$A'),
        allOf(contains('late String id;'), contains('int? size;')),
      );
    });

    for (final directive in ['include', 'skip']) {
      test('with @$directive on the field itself', () async {
        final code = await _generate(
          'query Q(\$x: Boolean!) { user { id name @$directive(if: \$x) } }',
        );
        expect(
          declaration(code, r'Q$Query$User'),
          allOf(contains('late String id;'), contains('String? name;')),
        );
      });
    }

    test('with the directive on an aliased object at the root', () async {
      final code = await generateCode(
        schema: 'type Query { user: User! } type User { id: ID! }',
        query: r'query Q($x: Boolean!) { me: user @include(if: $x) { id } }',
      );
      expect(declaration(code, r'Q$Query'), contains(r'Q$Query$Me? me;'));
      expect(declaration(code, r'Q$Query$Me'), contains('late String id;'));
    });

    test('with the directive in a named fragment, which stays', () async {
      final code = await _generate(r'''
        query Q($x: Boolean!) { user { ...F } }
        fragment F on User { id name @include(if: $x) }
      ''');
      expect(
        declaration(code, 'FMixin'),
        allOf(contains('late String id;'), contains('String? name;')),
      );
      expect(declaration(code, r'Q$Query$User'), contains('FMixin'));
    });

    test('unless it is also selected without the directive', () async {
      final code = await _generate(r'''
        query Q($x: Boolean!) {
          user {
            name @include(if: $x)
            name
            owner @include(if: $x) { name }
            owner { email }
          }
        }
      ''');
      expect(
        declaration(code, r'Q$Query$User'),
        contains('late String name;'),
      );
      expect(
        declaration(code, r'Q$Query$User$Owner'),
        allOf(contains('String? name;'), contains('late String email;')),
      );
    });

    test('inside an object that two conditions can select', () async {
      final code = await _generate(r'''
        query Q($x: Boolean!, $y: Boolean!) {
          user {
            owner @include(if: $x) { name }
            owner @include(if: $y) { email }
          }
          a {
            owner @include(if: $x) { name }
            owner @include(if: $x) { email }
          }
        }
      ''');
      expect(
        declaration(code, r'Q$Query$User$Owner'),
        allOf(contains('String? name;'), contains('String? email;')),
      );
      expect(
        declaration(code, r'Q$Query$A$Owner'),
        allOf(contains('late String name;'), contains('late String email;')),
      );
    });

    for (final (place, query, type) in [
      (
        'the fragment',
        'node { __typename id ... on A { ...F } } } '
            r'fragment F on A { id @include(if: $x) size }',
        'late String id;',
      ),
      (
        'the class that it extends',
        r'node { __typename id @include(if: $x) ... on A { ...F } } } '
            'fragment F on A { id size }',
        'String? id;',
      ),
    ]) {
      test('only in $place, so the mixin is replaced', () async {
        final code = await _generate('query Q(\$x: Boolean!) { $query');
        final a = declaration(code, r'Q$Query$Node$A');
        expect(a, allOf(contains(type), contains('late int size;')));
        expect(a, isNot(contains('FMixin')));
      });
    }
  });

  test(
    'a field that the mixin has with another type replaces the mixin',
    () async {
      final code = await _generate('''
      query Q { user { ...F ... on User { owner { email } } } }
      fragment F on User { owner { name } }
    ''');
      expect(declaration(code, r'Q$Query$User'), isNot(contains('FMixin')));
      expect(
        declaration(code, r'Q$Query$User$Owner'),
        allOf(contains('String name;'), contains('String email;')),
      );
    },
  );

  test('the document has a type for each inline fragment', () async {
    final code = await generateCode(
      schema: _schema,
      query: 'query Q { user { ... { id } owner { ... { name } } } }',
    );
    for (final type in ['User', 'Owner']) {
      expect(
        code,
        contains(
          'InlineFragmentNode(typeCondition: TypeConditionNode('
          "on: NamedTypeNode(name: NameNode(value: '$type')",
        ),
      );
    }
  });

  test('a class has the mixins of all nested spreads', () async {
    final code = await _generate('''
      query Q { u { __typename ... on A { ...X } } user { ...P } }
      fragment X on A { size ...Y }
      fragment Y on A { id ...Z }
      fragment Z on A { owner { ...V } }
      fragment P on User { owner { ...V } }
      fragment V on Owner { name ...W }
      fragment W on Owner { email }
    ''');
    expect(
      declaration(code, r'Q$Query$U$A'),
      contains('with Equatable,XMixin,YMixin,ZMixin'),
    );
    expect(
      declaration(code, r'PMixin$Owner'),
      contains('with Equatable,VMixin,WMixin'),
    );
  });
}
