import 'package:build/build.dart';
import 'package:build_test/build_test.dart';
import 'package:dartpollo_generator/builder.dart';
import 'package:dartpollo_generator/generator/helpers.dart';
import 'package:test/test.dart';

/// Ends a literal that only has its quotes escaped, and uses everything else
/// that is special in a Dart string.
const _text = r"""x\\') evil $y ${z} \"q\" \n \r""";
const _literal = r"""'x\\\') evil \$y \${z} "q" \n \r'""";

/// The same text in a document, with the escapes that GraphQL needs.
const _sentLiteral = r"""'x\\\\\') evil \$y \${z} \\"q\\" \\n \\r'""";

void main() {
  test('a literal holds any text', () {
    expect(dartStringLiteral('plain "text"'), "'plain \"text\"'");
    expect(
      dartStringLiteral('x\\\') evil \$y \${z} "q" \n \r'),
      _literal,
    );
  });

  for (final optimize in [false, true]) {
    test(
      'text from a schema and an operation stays text '
      '(optimize_document_nodes: $optimize)',
      () async {
        late String generated;
        await testBuilder(
          graphQLQueryBuilder(
            BuilderOptions({
              'optimize_document_nodes': optimize,
              'schema_mapping': [
                {
                  'schema': 'api.schema.graphql',
                  'queries_glob': 'queries/**.graphql',
                },
              ],
            }),
          ),
          {
            'a|api.schema.graphql':
                '''
                type Query {
                  field(text: String, in: In): Kind @deprecated(reason: "$_text")
                }
                input In { old: [String] @deprecated(reason: "$_text") }
                enum Kind { OLD @deprecated(reason: "$_text") }
                ''',
            'a|queries/query.graphql':
                '''
                query Q(\$a: String = "$_text", \$b: In = {old: ["$_text"]}) {
                  one: field(text: \$a, in: \$b)
                  two: field(text: "$_text", in: {old: ["$_text"]})
                }
                ''',
          },
          outputs: {
            'a|lib/__generated__/**.graphql.dart': decodedMatches(
              predicate<String>((text) {
                generated = text;
                return true;
              }),
            ),
          },
        );

        // Two fields, one input field and one enum value.
        expect('@Deprecated($_literal)'.allMatches(generated), hasLength(4));
        expect(_literal.allMatches(generated), hasLength(4));
        // Two defaults and two arguments.
        expect(_sentLiteral.allMatches(generated), hasLength(4));
        expect('evil'.allMatches(generated), hasLength(8));
        // Required by StringValueNode.
        expect(
          'StringValueNode('.allMatches(generated).length,
          'isBlock: '.allMatches(generated).length,
        );
      },
    );
  }
}
