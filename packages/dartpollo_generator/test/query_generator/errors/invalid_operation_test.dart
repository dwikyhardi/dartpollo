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

  for (final (name, query, message) in [
    (
      'an object field without a selection',
      'query Q { o }',
      'The field "o" has the type "O", so it needs a selection.',
    ),
    (
      'an output type in an input type',
      r'query Q($i: I) { f(i: $i) }',
      'The input field "bad" has the type "O", which is not an input type.',
    ),
    (
      'an output type for a variable',
      r'query Q($o: [O]) { f }',
      r'The variable "$o" has the type "O", which is not an input type.',
    ),
  ]) {
    test(name, () async {
      expect(
        await _errors(
          schema: '''
            type Query { o: O f(i: I): Int }
            type O { a: Int }
            input I { bad: [O!] }
          ''',
          queries: {'query': query},
        ),
        contains(message),
      );
    });
  }

  test(
    'a syntax error after an escaped backslash has the right column',
    () async {
      final errors = await _errors(
        schema: 'type Query { a(s: String): Int }',
        queries: {'query': r'{ a(s: "\\") ? }'},
      );
      expect(errors, contains('line 1, column 14 of queries/query.graphql'));
      expect(errors, contains(r'{ a(s: "\\") ? }'));
    },
  );
}
