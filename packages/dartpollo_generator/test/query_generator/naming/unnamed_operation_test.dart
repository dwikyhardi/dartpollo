import 'package:build/build.dart';
import 'package:build_test/build_test.dart';
import 'package:dartpollo_generator/builder.dart';
import 'package:dartpollo_generator/generator/data/data.dart';
import 'package:gql/language.dart';
import 'package:test/test.dart';

void main() {
  for (final glob in ['queries/**.graphql', 'queries/*.graphql']) {
    test(
      'unnamed operations under $glob are named after their files',
      () async {
        late List<String> classes;
        final documents = <String, String>{};
        await testBuilder(
          graphQLQueryBuilder(
              BuilderOptions({
                'schema_mapping': [
                  {'schema': 'api.schema.graphql', 'queries_glob': glob},
                ],
              }),
            )
            ..onBuild = (LibraryDefinition library) {
              for (final query in library.queries) {
                documents[query.operationName] = printNode(query.document);
              }
            },
          {
            'a|api.schema.graphql': 'type Query { p: P } type P { id: ID }',
            'a|queries/one.graphql': '{ p { id } }',
            'a|queries/3d-view.graphql': '{ p { id } }',
            'a|queries/two file.graphql': 'query { ... on Query { p { id } } }',
          },
          outputs: {
            'a|lib/__generated__/${glob.split('/').last}.dart': decodedMatches(
              predicate<String>((code) {
                classes = [
                  for (final match in RegExp(r'class (\S+)').allMatches(code))
                    match[1]!,
                ];
                return true;
              }),
            ),
          },
        );
        expect(
          classes,
          containsAll([r'One$Query$P', r'One$Query', 'OneQuery']),
        );
        // Servers refuse an operation name that the document does not have.
        expect(documents, {
          'one': startsWith('query one {'),
          'two_file': startsWith('query two_file {'),
          '_3d_view': startsWith('query _3d_view {'),
        });
        expect(classes, everyElement(matches(RegExp(r'^[\w$]+$'))));
      },
    );
  }
}
