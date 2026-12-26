import 'package:build/build.dart';
import 'package:build_test/build_test.dart';
import 'package:dartpollo_generator/builder.dart';
import 'package:dartpollo_generator/generator/data/data.dart';
import 'package:gql/ast.dart';
import 'package:gql/language.dart';
import 'package:test/test.dart';

const _schema = '''
  schema { query: Root subscription: Events }
  type Root { a: A u: U }
  type Events { messageAdded: A u: U }
  type A { id: ID b: B }
  type B { name: String }
  union U = A | B
''';

/// The sent document of the only operation, on one line, and the generated
/// code.
Future<({String document, String code})> _build(
  String query, {
  String? fragments,
  String schema = _schema,
}) async {
  late DocumentNode document;
  late String code;
  final builder =
      graphQLQueryBuilder(
          BuilderOptions({
            if (fragments != null) 'fragments_glob': 'fragments/**.graphql',
            'schema_mapping': const [
              {
                'schema': 'api.schema.graphql',
                'queries_glob': 'queries/**.graphql',
                'append_type_name': true,
              },
            ],
          }),
        )
        ..onBuild = (LibraryDefinition library) {
          document = library.queries.single.document;
        };
  await testBuilder(
    builder,
    {
      'a|api.schema.graphql': schema,
      'a|queries/query.graphql': query,
      'a|fragments/f.graphql': ?fragments,
    },
    outputs: {
      'a|lib/__generated__/**.graphql.dart': decodedMatches(
        predicate<String>((text) {
          code = text;
          return true;
        }),
      ),
    },
  );
  return (document: _oneLine(document), code: code);
}

String _oneLine(DocumentNode document) =>
    printNode(document).replaceAll(RegExp(r'\s+'), ' ').trim();

void main() {
  for (final (what, query, sent) in [
    (
      'every selection set',
      'query Q { a { b { name } } u { ... on A { id } } }',
      'query Q { a { b { name __typename } __typename } '
          'u { ... on A { id __typename } __typename } __typename }',
    ),
    (
      'every selection set of a fragment',
      'query Q { a { ...F } } fragment F on A { b { name } }',
      'query Q { a { ...F __typename } __typename } '
          'fragment F on A { b { name __typename } __typename }',
    ),
    (
      'a selection set once',
      'query Q { __typename a { __typename id } }',
      'query Q { __typename a { __typename id } }',
    ),
    (
      'a selection set beside an alias',
      'query Q { kind: __typename a { kind: __typename id } }',
      'query Q { kind: __typename a { kind: __typename id __typename } '
          '__typename }',
    ),
    (
      'a subscription below its root',
      'subscription S { messageAdded { b { name } } }',
      'subscription S { messageAdded { b { name __typename } __typename } }',
    ),
    (
      'a subscription below an inline fragment on its root',
      'subscription S { ... on Events { ... on Events { messageAdded { id } } } }',
      'subscription S { ... on Events { ... on Events { '
          'messageAdded { id __typename } } } }',
    ),
    (
      'a subscription below a named fragment on its root',
      'subscription S { ...F } fragment F on Events { messageAdded { id } }',
      'subscription S { ...F } '
          'fragment F on Events { messageAdded { id __typename } }',
    ),
  ]) {
    test('append_type_name adds the type name to $what', () async {
      expect((await _build(query)).document, sent);
    });
  }

  test('append_type_name leaves the root of a subscription alone in shared '
      'fragments', () async {
    final result = await _build(
      'subscription S { ...F }',
      fragments: 'fragment F on Events { u { ... on A { id } } }',
    );
    expect(
      result.document,
      'subscription S { ...F } fragment F on Events { '
      'u { ... on A { id __typename } __typename } }',
    );
  });

  test('an inline fragment without a type can be printed', () async {
    final result = await _build(
      r'query Q($x: Boolean!) { a { ... @include(if: $x) { b { ... { name } } } } '
      '...F } fragment F on Root { ... { a { id } } }',
    );
    expect(
      result.document,
      r'query Q($x: Boolean!) { a { ... on A @include(if: $x) { b { '
      '... on B { name __typename } __typename } __typename } __typename } '
      '...F __typename } '
      'fragment F on Root { ... on Root { a { id __typename } __typename } '
      '__typename }',
    );
  });

  test('a type named Subscription is no root when the schema declares its '
      'roots without it', () async {
    final result = await _build(
      'query Q { s { ...F } } fragment F on Subscription { plan }',
      schema: '''
        schema { query: Query }
        type Query { s: Subscription }
        type Subscription { plan: String }
      ''',
    );
    expect(
      result.document,
      'query Q { s { ...F __typename } __typename } '
      'fragment F on Subscription { plan __typename }',
    );
  });

  test('a subscription root can be declared in extend schema', () async {
    final result = await _build(
      'subscription S { ...F } fragment F on Events { n }',
      schema: '''
        schema { query: Query }
        extend schema { subscription: Events }
        type Query { n: Int }
        type Events { n: Int }
      ''',
    );
    expect(
      result.document,
      'subscription S { ...F } fragment F on Events { n }',
    );
  });

  test('a class has the type name it uses to choose the union type', () async {
    final result = await _build('query Q { u { ... on A { id } } }');
    final union = result.code
        .split('@JsonSerializable')
        .singleWhere((c) => c.contains(r'class Q$Root$U extends'));
    expect(union, contains(r'switch ($$typename)'));
    expect(
      union,
      contains(r"@JsonKey(name: '__typename') String? $$typename;"),
    );
  });

  test('an aliased type name keeps its own property', () async {
    final result = await _build('query Q { kind: __typename a { id } }');
    final root = result.code
        .split('@JsonSerializable')
        .singleWhere((c) => c.contains(r'class Q$Root extends'));
    expect(root, contains(r'String? kind;'));
    expect(r'String? $$typename;'.allMatches(root), hasLength(1));
  });
}
