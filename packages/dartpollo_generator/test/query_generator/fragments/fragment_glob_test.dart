import 'package:build/build.dart';
import 'package:build_test/build_test.dart';
import 'package:dartpollo_generator/builder.dart';
import 'package:test/test.dart';

void main() {
  test(
    'One builder notices a changed file of the top-level fragments_glob',
    () async {
      GraphQLQueryBuilder builder() => GraphQLQueryBuilder(
        const BuilderOptions({
          'fragments_glob': '**.frag',
          'schema_mapping': [
            {'schema': 'schema.graphql', 'queries_glob': 'lib/a.graphql'},
          ],
        }),
      );
      Future<String> build(GraphQLQueryBuilder builder, String fields) async {
        final result = await testBuilder(
          builder,
          {
            'app|schema.graphql':
                'type User { id: ID! name: String } type Query { user: User }',
            'app|lib/a.graphql': 'query A { user { ...F } }',
            'app|f.frag': 'fragment F on User { $fields }',
          },
          rootPackage: 'app',
          flattenOutput: true,
        );
        return result.readerWriter.testing.readString(result.outputs.single);
      }

      final kept = builder();
      final old = await build(kept, 'id');
      final fresh = await build(builder(), 'id name');
      expect(fresh, isNot(old));
      expect(await build(kept, 'id name'), fresh);
    },
  );
}
