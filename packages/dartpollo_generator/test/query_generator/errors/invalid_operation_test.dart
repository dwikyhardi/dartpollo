import 'package:build/build.dart';
import 'package:build_test/build_test.dart';
import 'package:dartpollo_generator/builder.dart';
import 'package:test/test.dart';

/// The errors of a build that must fail.
Future<String> _errors({
  required String schema,
  required Map<String, String> queries,
}) async {
  final logs = <String>[];
  final result = await testBuilder(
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
    {
      'a|api.schema.graphql': schema,
      for (final MapEntry(:key, :value) in queries.entries)
        'a|queries/$key.graphql': value,
    },
    onLog: (log) => logs.add(log.message),
  );
  expect(result.succeeded, isFalse);
  return logs.join('\n');
}

void main() {
  test('operation files without an operation', () async {
    expect(
      await _errors(
        schema: 'type Query { a: Int }',
        queries: {'one': 'fragment F on Query { a }', 'two': '# nothing'},
      ),
      contains('GraphQL file contains no operations'),
    );
  });
}
