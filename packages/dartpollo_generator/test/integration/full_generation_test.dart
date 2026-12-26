import 'package:build/build.dart';
import 'package:build_test/build_test.dart';
import 'package:dartpollo_generator/builder.dart';
import 'package:logging/logging.dart';
import 'package:test/test.dart';

void main() {
  group('Full Generation Integration Tests', () {
    setUp(() {
      Logger.root.level = Level.WARNING; // Reduce noise in tests
    });

    group('Error Handling Integration', () {
      test('should handle schema validation errors gracefully', () async {
        const invalidSchema = '''
          type Query {
            user: NonExistentType
          }
        ''';

        const query = '''
          query GetUser {
            user {
              id
            }
          }
        ''';

        final builder = graphQLQueryBuilder(
          const BuilderOptions({
            'schema_mapping': [
              {
                'schema': 'invalid.schema.graphql',
                'queries_glob': 'queries/**.graphql',
              },
            ],
          }),
        )..onBuild = expectAsync1((_) {}, count: 0);

        // Builder logs errors instead of throwing
        final logs = <String>[];
        await testBuilder(
          builder,
          {
            'a|invalid.schema.graphql': invalidSchema,
            'a|queries/get_user.graphql': query,
          },
          outputs: {},
          onLog: (log) => logs.add(log.toString()),
        );

        expect(
          logs.any((l) => l.contains('NonExistentType') || l.contains('Error')),
          isTrue,
        );
      });

      test('should handle query validation errors gracefully', () async {
        const validSchema = '''
          type Query {
            user: User
          }
          
          type User {
            id: ID!
            name: String
          }
        ''';

        const invalidQuery = '''
          query GetUser {
            user {
              id
              nonExistentField
            }
          }
        ''';

        final builder = graphQLQueryBuilder(
          const BuilderOptions({
            'schema_mapping': [
              {
                'schema': 'valid.schema.graphql',
                'queries_glob': 'queries/**.graphql',
              },
            ],
          }),
        )..onBuild = expectAsync1((_) {}, count: 0);

        // Builder logs errors instead of throwing
        final logs = <String>[];
        await testBuilder(
          builder,
          {
            'a|valid.schema.graphql': validSchema,
            'a|queries/invalid_query.graphql': invalidQuery,
          },
          outputs: {},
          onLog: (log) => logs.add(log.toString()),
        );

        expect(
          logs.any(
            (l) => l.contains('nonExistentField') || l.contains('Error'),
          ),
          isTrue,
        );
      });
    });
  });
}
