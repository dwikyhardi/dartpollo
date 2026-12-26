import 'package:dartpollo_mock/dartpollo_mock.dart';
import 'package:test/test.dart';

import 'ask.dart';

void main() {
  /// Items P-1, P-2, ... with these [records], in a schema with [args].
  MockLink items(
    String args, {
    List<Json> records = const [],
    int? count,
    String fields = '',
    String types = '',
  }) => MockApi(
    '''
      scalar DateTime
      type P { id: ID! $fields }
      type Query { ps($args): [P!]! }
      $types
    ''',
    settings: MockSettings(
      types: {'P': MockType(count: count ?? records.length, records: records)},
    ),
  ).link();

  Future<List<Object?>> idsOf(
    MockLink mock,
    String args, [
    Json variables = const {},
    String definitions = '',
  ]) async {
    final data = await mock.ask(
      'query $definitions { ps($args) { id } }',
      variables,
    );
    return [for (final item in data['ps']! as List) (item as Json)['id']];
  }

  List<String> range(int from, int to) => [
    for (var i = from; i <= to; i++) 'P-$i',
  ];

  group('a plural argument filters by the field', () {
    for (final (plural, field) in const [
      ('statuses', 'status'),
      ('houses', 'house'),
      ('categories', 'category'),
      ('movies', 'movie'),
      ('buses', 'bus'),
      ('boxes', 'box'),
      ('sizes', 'size'),
      ('addresses', 'address'),
      ('colors', 'color'),
    ]) {
      test('$plural and $field', () async {
        final mock = items(
          '$plural: [String!]',
          fields: '$field: String!',
          records: [
            {field: 'A'},
            {field: 'B'},
            {field: 'C'},
          ],
        );
        expect(await idsOf(mock, '$plural: ["A", "C"]'), ['P-1', 'P-3']);
      });
    }
  });

  group('a list of IDs filters by a related object', () {
    final mock = items(
      'authors: [ID!], author: [ID!], authorIn: [ID!], authorIds: [ID!], '
      'tags: [ID!]',
      fields: 'author: User! tags: [User!]!',
      types: 'type User { id: ID! name: String! }',
      records: [
        {
          'author': 'User-1',
          'tags': ['User-4'],
        },
        {
          'author': 'User-2',
          'tags': ['User-5', 'User-6'],
        },
        {'author': 'User-3', 'tags': <Object?>[]},
      ],
    );
    for (final name in const ['authors', 'author', 'authorIn', 'authorIds']) {
      test('given as $name', () async {
        expect(await idsOf(mock, '$name: ["User-1", "User-3"]'), [
          'P-1',
          'P-3',
        ]);
        expect(await idsOf(mock, '$name: ["User-9"]'), isEmpty);
      });
    }

    test('one ID is a list of one', () async {
      expect(await idsOf(mock, 'author: "User-2"'), ['P-2']);
    });

    test('of a field that is a list', () async {
      expect(await idsOf(mock, 'tags: ["User-4", "User-6"]'), ['P-1', 'P-2']);
    });
  });

  group('a page number without a size', () {
    test('gives every item once', () async {
      final mock = items('page: Int', count: 30);
      expect(await idsOf(mock, 'page: 1'), range(1, 20));
      expect(await idsOf(mock, 'page: 2'), range(21, 30));
      expect(await idsOf(mock, 'page: 3'), isEmpty);
    });

    test('is not needed', () async {
      final mock = items('page: Int, limit: Int', count: 30);
      expect(await idsOf(mock, 'page: null'), range(1, 30));
      expect(await idsOf(mock, 'page: 2, limit: 5'), range(6, 10));
    });

    test('works in an object', () async {
      final mock = items(
        'pagination: Paging',
        types: 'input Paging { page: Int }',
        count: 30,
      );
      expect(await idsOf(mock, 'pagination: {page: 1}'), range(1, 20));
      expect(await idsOf(mock, 'pagination: {page: 2}'), range(21, 30));
    });
  });
}
