import 'package:build/build.dart';
import 'package:build_test/build_test.dart';
import 'package:dartpollo_generator/builder.dart';
import 'package:logging/logging.dart';
import 'package:test/test.dart';

Future<List<String>> _warnings(List<String?> outputs) async {
  final warnings = <String>[];
  await testBuilder(
    graphQLQueryBuilder(
      BuilderOptions({
        'schema_mapping': [
          for (final (i, output) in outputs.indexed)
            {
              'schema': 'api.schema.graphql',
              'queries_glob': 'queries/q$i.graphql',
              'output': ?output,
            },
        ],
      }),
    ),
    {
      'a|api.schema.graphql': 'type Query { a: Int }',
      for (final i in outputs.indexed)
        'a|queries/q${i.$1}.graphql': 'query Q { a }',
    },
    // The files are at the automatic paths.
    outputs: {
      for (final i in outputs.indexed)
        'a|lib/__generated__/q${i.$1}.graphql.dart': anything,
    },
    onLog: (log) {
      if (log.level == Level.WARNING) warnings.add(log.message);
    },
  );
  return warnings;
}

void main() {
  test('one warning names every mapping with an output', () async {
    final warnings = await _warnings(['lib/a.dart', null, 'lib/b.dart']);
    expect(warnings, hasLength(1));
    expect(
      warnings.single,
      allOf(
        contains('queries/q0.graphql (output: lib/a.dart)'),
        contains('queries/q2.graphql (output: lib/b.dart)'),
        isNot(contains('q1.graphql')),
      ),
    );
  });

  test('no warning without an output', () async {
    expect(await _warnings([null]), isEmpty);
  });
}
