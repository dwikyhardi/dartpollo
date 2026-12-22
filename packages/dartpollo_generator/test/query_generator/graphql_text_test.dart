import 'package:build/build.dart';
import 'package:build_test/build_test.dart';
import 'package:dartpollo_generator/builder.dart';
import 'package:dartpollo_generator/generator/graphql_source.dart';
import 'package:dartpollo_generator/generator/helpers.dart';
import 'package:gql/ast.dart';
import 'package:test/test.dart';

/// GraphQL text in a schema, with the value the GraphQL spec gives it.
const _cases = <String, String>{
  // An escaped backslash followed by `u0041` is not a Unicode escape.
  r'"\\u0041"': r'\u0041',
  r'"\\\u0041"': r'\A',
  r'"\u0041\\n"': r'A\n',
  // The first line of a block string has no indentation to remove.
  '"""  first\n    second\n      third\n"""': '  first\nsecond\n  third',
  '"""ab\n    c"""': 'ab\nc',
  // These already worked, and must keep working.
  r'"""a \""" b"""': 'a """ b',
  '"""\n\n    x\n      y\n  \n"""': 'x\n  y',
  '"""   only"""': '   only',
};

Future<String> _generate(Map<String, String> assets) async {
  late String generated;
  await testBuilder(
    graphQLQueryBuilder(
      const BuilderOptions({
        'schema_mapping': [
          {
            'schema': 'api.schema.graphql',
            'queries_glob': 'queries/**.graphql',
          },
        ],
      }),
    ),
    assets,
    outputs: {
      'a|lib/__generated__/**.graphql.dart': decodedMatches(
        predicate<String>((text) {
          generated = text;
          return true;
        }),
      ),
    },
  );
  return generated;
}

class _Texts extends RecursiveVisitor {
  final texts = <String>[];

  @override
  void visitStringValueNode(StringValueNode node) => texts.add(node.value);
}

void main() {
  test('text in an operation has the value the GraphQL spec gives it', () {
    final sources = _cases.keys.toList();
    final source = [
      '# "\\\\u0041" and """ in a comment stay as they are',
      'query Q {',
      for (var i = 0; i < sources.length; i++) '  f$i: f(t: ${sources[i]})',
      '}',
    ].join('\n');

    expect(
      (_Texts()..visitDocumentNode(parseGraphQL(source))).texts,
      _cases.values,
    );
    final repaired = repairStrings(source);
    expect(repaired.split('\n').first, source.split('\n').first);
    expect(repaired.split('\n'), hasLength(source.split('\n').length));
  });

  test('text in a schema has the value the GraphQL spec gives it', () async {
    final sources = _cases.keys.toList();
    final generated = await _generate({
      'a|api.schema.graphql': [
        'type Query {',
        for (var i = 0; i < sources.length; i++)
          '  f$i: Int @deprecated(reason: ${sources[i]})',
        '}',
      ].join('\n'),
      'a|queries/query.graphql': [
        'query Q {',
        for (var i = 0; i < sources.length; i++) '  f$i',
        '}',
      ].join('\n'),
    });

    for (final MapEntry(:key, :value) in _cases.entries) {
      expect(
        generated,
        contains('@Deprecated(${dartStringLiteral(value)})'),
        reason: key,
      );
    }
  });

  test('a non-null variable with a default value is optional', () async {
    final generated = await _generate({
      'a|api.schema.graphql': '''
        type Query { f(a: Int, b: Int, c: [Int!], d: Int): Int }
      ''',
      'a|queries/query.graphql': r'''
        query Q($a: Int! = 1, $b: Int!, $c: [Int!]! = [1], $d: Int = 2) {
          f(a: $a, b: $b, c: $c, d: $d)
        }
      ''',
    });

    expect(
      generated,
      contains('QArguments({this.a, required this.b, this.c, this.d, });'),
    );
    // Sending null for a non-null variable is an error, so leave it out.
    expect(generated, contains('@JsonKey(includeIfNull: false) final int? a;'));
    expect(generated, contains('late int b;'));
    expect(
      generated,
      contains('@JsonKey(includeIfNull: false) final List<int>? c;'),
    );
    expect(generated, contains('@JsonKey(includeIfNull: false) final int? d;'));
    // The document still declares the variables as non-null.
    expect(
      generated,
      contains(
        "type: NamedTypeNode(name: NameNode(value: 'Int'), isNonNull: true, ), "
        "defaultValue: DefaultValueNode(value: IntValueNode(value: '1'))",
      ),
    );
  });
}
