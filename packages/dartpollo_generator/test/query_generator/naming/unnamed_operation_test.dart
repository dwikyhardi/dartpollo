import 'package:build/build.dart';
import 'package:build_test/build_test.dart';
import 'package:dartpollo_generator/builder.dart';
import 'package:test/test.dart';

void main() {
  for (final glob in ['queries/**.graphql', 'queries/*.graphql']) {
    test(
      'unnamed operations under $glob are named after their files',
      () async {
        late List<String> classes;
        await testBuilder(
          graphQLQueryBuilder(
            BuilderOptions({
              'schema_mapping': [
                {'schema': 'api.schema.graphql', 'queries_glob': glob},
              ],
            }),
          ),
          {
            'a|api.schema.graphql': 'type Query { p: P } type P { id: ID }',
            'a|queries/one.graphql': '{ p { id } }',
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
        expect(classes, everyElement(matches(RegExp(r'^[\w$]+$'))));
      },
    );
  }
}
