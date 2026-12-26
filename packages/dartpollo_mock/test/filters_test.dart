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

  group('paging names in a filter', () {
    final mock = items(
      'first: Int, after: String, before: String, count: Int, '
      'filter: Where, where: Where, createdAt: Dates, pagination: Paging, '
      'input: Input, filterAndPaging: Input',
      fields: 'count: Int! createdAt: DateTime! status: String! author: User!',
      types: '''
        type User { id: ID! size: Int! }
        input Dates { after: DateTime before: DateTime }
        input Numbers { max: Int gt: Int }
        input Users { size: Int }
        input Where {
          count: Int createdAt: Dates created: Dates likes: Numbers
          author: Users not: Where or: [Where!] status: String limit: Int
          pagination: Paging
        }
        input Paging { first: Int after: String size: Int page: Int }
        input Input { count: Int first: Int status: String filter: Where }
      ''',
      records: [
        for (final (i, count) in [3, 7, 3, 7, 7, 3].indexed)
          {
            'count': count,
            'createdAt': '2025-0${i + 1}-01T00:00:00Z',
            'status': i < 4 ? 'A' : 'B',
            'author': 'User-${i + 1}',
          },
      ],
    );

    test('compare dates', () async {
      const date = '"2025-03-01T00:00:00Z"';
      for (final name in const ['filter', 'where']) {
        expect(
          await idsOf(mock, '$name: {createdAt: {after: $date}}'),
          range(4, 6),
        );
        expect(
          await idsOf(mock, '$name: {createdAt: {before: $date}}'),
          range(1, 2),
        );
      }
      expect(await idsOf(mock, 'createdAt: {after: $date}'), range(4, 6));
      expect(
        await idsOf(mock, 'filter: {not: {createdAt: {after: $date}}}'),
        range(1, 3),
      );
    });

    test('compare numbers', () async {
      const threes = ['P-1', 'P-3', 'P-6'];
      expect(await idsOf(mock, 'filter: {count: 3}'), threes);
      expect(await idsOf(mock, 'filter: {or: [{count: 3}]}'), threes);
      expect(await idsOf(mock, 'filter: {not: {count: 7}}'), threes);
      expect(await idsOf(mock, 'input: {filter: {count: 3}}'), threes);
    });

    test('belong to the related object', () async {
      final data = await mock.ask('{ ps { author { size } } }');
      final size =
          (((data['ps']! as List)[4] as Json)['author']! as Json)['size'];
      final found = await idsOf(mock, 'filter: {author: {size: $size}}');
      expect(found, contains('P-5'));
      expect(found.length, lessThan(6));
    });

    test('do nothing when the filter is not understood', () async {
      expect(
        await idsOf(mock, 'filter: {created: {after: "2025-03-01"}}'),
        range(1, 6),
      );
      expect(await idsOf(mock, 'filter: {likes: {max: 2}}'), range(1, 6));
    });

    test('do not disturb the paging next to it', () async {
      expect(
        await idsOf(
          mock,
          'filter: {createdAt: {after: "2025-01-15T00:00:00Z"}}, '
          'pagination: {first: 2}',
        ),
        ['P-2', 'P-3'],
      );
      expect(
        await idsOf(mock, 'filter: {count: 3}, pagination: {size: 1, page: 2}'),
        ['P-3'],
      );
      expect(await idsOf(mock, 'filter: {count: 7}, first: 2'), ['P-2', 'P-4']);
    });

    test('page in a paging object inside a filter', () async {
      expect(
        await idsOf(mock, 'filter: {status: "A", pagination: {size: 3}}'),
        range(1, 3),
      );
      expect(
        await idsOf(mock, 'where: {pagination: {page: 2, size: 5}}'),
        ['P-6'],
      );
      expect(
        await idsOf(mock, 'filterAndPaging: {first: 2, status: "B"}'),
        range(5, 6),
      );
    });

    test('page when they are not in a filter', () async {
      expect(await idsOf(mock, 'count: 2'), range(1, 2));
      expect(await idsOf(mock, 'input: {first: 2, status: "B"}'), range(5, 6));
      expect(await idsOf(mock, 'input: {count: 2}'), range(1, 2));
      expect(await idsOf(mock, 'filter: {status: "A", limit: 3}'), range(1, 3));
    });
  });

  test(
    'paging objects with other names, and related objects',
    () async {
      final names = [
        'page', 'paging', 'pageable', 'pager', 'paged', 'options', 'cursor', //
        'slice', 'window',
      ];
      final mock = MockApi(
        '''
      type P {
        id: ID! count: Int! home: Page! landingPage: Page! author: User!
      }
      type Page { id: ID! size: Int! publishedAt: DateTime! }
      type User { id: ID! name: String! }
      scalar DateTime
      input Dates { after: DateTime before: DateTime }
      input Paging { size: Int count: Int }
      input PageWhere { size: Int publishedAt: Dates }
      input UserWhere { created: Dates }
      input Where {
        ${names.map((name) => '$name: Paging').join(' ')}
        landingPage: PageWhere author: UserWhere
      }
      type Query {
        ps(filter: Where, landingPage: PageWhere, author: UserWhere): [P!]!
      }
      ''',
        settings: MockSettings(
          types: {
            'P': MockType(
              count: 8,
              records: [
                for (var i = 1; i <= 8; i++)
                  {'id': 'P-$i', 'count': 7, 'landingPage': 'Page-$i'},
              ],
            ),
            'Page': MockType(
              count: 8,
              records: [
                for (var i = 1; i <= 8; i++)
                  {
                    'id': 'Page-$i',
                    'size': i,
                    'publishedAt': '2025-0$i-01T00:00:00Z',
                  },
              ],
            ),
          },
        ),
      ).link();
      final range = [for (var i = 1; i <= 8; i++) 'P-$i'];
      for (final name in names) {
        for (final size in ['size', 'count']) {
          expect(
            await idsOf(mock, 'filter: {$name: {$size: 3}}'),
            range.take(3),
            reason: '$name $size',
          );
        }
      }
      const later = '{after: "2025-06-15T00:00:00Z"}';
      for (final args in [
        'landingPage: {publishedAt: $later}',
        'filter: {landingPage: {publishedAt: $later}}',
      ]) {
        expect(await idsOf(mock, args), range.skip(6), reason: args);
      }
      expect(await idsOf(mock, 'filter: {landingPage: {size: 2}}'), ['P-2']);
      // User has no field "created", so this says nothing about P.
      for (final args in [
        'author: {created: $later}',
        'filter: {author: {created: $later}}',
      ]) {
        expect(await idsOf(mock, args), range, reason: args);
      }
    },
  );

  test('after and before are cursors outside a filter', () async {
    final mock = MockApi(
      '''
      type P { id: ID! createdAt: String! options: Options }
      type Options { color: String }
      type Edge { cursor: String! node: P! }
      type Page { edges: [Edge!]! }
      input Paging { after: String before: String }
      input Where { pagination: Paging }
      type Query {
        ps(
          after: String, before: String, pagination: Paging, options: Paging
          filter: Where
        ): Page!
      }
      ''',
      settings: const MockSettings(types: {'P': MockType(count: 5)}),
    ).link();
    Future<List<Json>> edges(String args) async {
      final data = await mock.ask(
        '{ ps$args { edges { cursor node { id } } } }',
      );
      return ((data['ps']! as Json)['edges']! as List).cast<Json>();
    }

    Object? id(Json edge) => (edge['node']! as Json)['id'];
    final all = await edges('');
    final second = '"${all[1]['cursor']}"';
    final fourth = '"${all[3]['cursor']}"';
    expect(
      (await edges('(after: $second, before: $fourth)')).map(id),
      ['P-3'],
    );
    for (final args in [
      'pagination: {after: $second}',
      'filter: {pagination: {after: $second}}',
      'options: {after: $second}',
    ]) {
      expect((await edges('($args)')).map(id), range(3, 5), reason: args);
    }
    expect(await mock.errors('{ ps(after: "x") { edges { cursor } } }'), [
      '"x" is not a cursor of this list.',
    ]);
  });

  test('a filter works on the types of an interface', () async {
    final mock = MockApi(
      '''
      interface Item { id: ID! count: Int! }
      type A implements Item { id: ID! count: Int! }
      type B implements Item { id: ID! count: Int! }
      input Where { count: Int }
      type Query { ps(filter: Where): [Item!]! }
      ''',
      settings: const MockSettings(
        types: {
          'A': MockType(count: 4, fields: {'count': 1}),
          'B': MockType(count: 4, fields: {'count': 2}),
        },
      ),
    ).link();
    final data = await mock.ask('{ ps(filter: {count: 2}) { __typename } }');
    expect(data['ps'], List.filled(4, {'__typename': 'B'}));
  });
}
