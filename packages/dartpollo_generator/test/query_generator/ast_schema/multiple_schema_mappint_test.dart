import 'package:build/build.dart';
import 'package:build_test/build_test.dart';
import 'package:dartpollo_generator/builder.dart';
import 'package:test/test.dart';

void main() {
  group('Multiple schema mapping', () {
    test(
      'Should search for definitions in correct schema',
      () {
        final anotherBuilder =
            graphQLQueryBuilder(
                const BuilderOptions({
                  'generate_helpers': true,
                  'schema_mapping': [
                    {
                      'schema': 'schemaA.graphql',
                      'queries_glob': 'queries/queryA.graphql',
                      'output': 'lib/outputA.graphql.dart',
                      'naming_scheme': 'pathedWithFields',
                    },
                    {
                      'schema': 'schemaB.graphql',
                      'queries_glob': 'queries/queryB.graphql',
                      'naming_scheme': 'pathedWithFields',
                    },
                  ],
                }),
              )
              ..onBuild = expectAsync1((definition) {
                log.fine(definition);

                // Check structural properties based on which query was processed
                final queryNames = definition.queries
                    .map((q) => q.operationName)
                    .toSet();
                if (queryNames.contains('BrowseArticles')) {
                  expect(definition.queries.first.classes.length, 3);
                } else if (queryNames.contains('BrowseRepositories')) {
                  expect(definition.queries.first.classes.length, 6);
                }
              }, count: 2);

        return testBuilder(
          anotherBuilder,
          {
            'a|schemaA.graphql': schemaA,
            'a|schemaB.graphql': schemaB,
            'a|queries/queryA.graphql': queryA,
            'a|queries/queryB.graphql': queryB,
          },
          outputs: {
            'a|lib/__generated__/queryA.graphql.dart': anything,
            'a|lib/__generated__/queryB.graphql.dart': anything,
          },
          onLog: print,
        );
      },
    );
  });
}

const schemaA = r'''
  schema {
    query: Query
  }

  type Query {
      articles: [Article!]
  }

  type Article {
    id: ID!
    title: String!
    articleType: ArticleType!
  }

  enum ArticleType {
    NEWS
    TUTORIAL
  }
''';

const schemaB = r'''
  schema {
    query: Query
  }

  type Query {
      repositories(notificationTypes: [NotificationOptionInput]): [Repository!]
  }

  type Repository {
    id: ID!
    title: String!
    privacy: Privacy!
    status: Status!
  }

  enum Privacy {
    PRIVATE
    PUBLIC
  }

  enum Status {
    ARCHIVED
    NORMAL
  }

  input NotificationOptionInput {
    type: NotificationType
    enabled: Boolean
  }

  enum NotificationType {
    ACTIVITY_MESSAGE
    ACTIVITY_REPLY
    FOLLOWING
    ACTIVITY_MENTION
  }
''';

const queryA = r'''
  query BrowseArticles {
    articles {
        id
        title
        articleType
    }
  }
''';

const queryB = r'''
  query BrowseRepositories($notificationTypes: [NotificationOptionInput]) {
    repositories(notificationTypes: $notificationTypes) {
        id
        title
        privacy
        status
    }
  }
''';
