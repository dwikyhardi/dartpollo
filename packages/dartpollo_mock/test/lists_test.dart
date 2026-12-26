import 'package:dartpollo_mock/dartpollo_mock.dart';
import 'package:test/test.dart';

import 'ask.dart';

void main() {
  test('page numbers describe the size that listLength allows', () async {
    final mock = MockApi(
      '''
        type Query { page(limit: Int, offset: Int, page: Int, last: Int): Items! }
        type Items { items: [Item!]! total: Int! totalPages: Int! page: Int! pageSize: Int! hasNextPage: Boolean! }
        type Item { id: ID! }
      ''',
      settings: const MockSettings(
        types: {'Item': MockType(count: 30)},
        limits: MockLimits(listLength: 5),
      ),
    ).link();
    Future<(int, Json)> page(String args) async {
      final data = await mock.ask(
        '{ page($args) { items { id } totalPages page pageSize hasNextPage } }',
      );
      final page = {...data['page']! as Json};
      final items = (page.remove('items')! as List).cast<Json>();
      expect(items, hasLength(5));
      return (int.parse('${items.first['id']}'.split('-').last), page);
    }

    for (final (args, first, number) in [
      ('limit: 100', 1, 1),
      ('limit: 100, offset: 5', 6, 2),
      ('limit: 100, page: 3', 11, 3),
      ('page: 2', 6, 2),
      ('last: 100', 26, 6),
    ]) {
      final (start, values) = await page(args);
      expect(start, first, reason: args);
      expect(values, {
        'totalPages': 6,
        'page': number,
        'pageSize': 5,
        'hasNextPage': number < 6,
      }, reason: args);
    }
  });

  test('a list of lists is generated', () async {
    const schema = '''
      type Query { flat: [Int!]! two: [[Int!]!]! three: [[[Int]]] ruled: [[Int!]!]! users: [[User!]!]! }
      type User { id: ID! grid: [[String!]!]! }
    ''';
    final mock = MockApi(
      schema,
      settings: const MockSettings(
        types: {
          'Query': MockType(fields: {'ruled': MockValue.between(1, 9)}),
          'User': MockType(count: 2),
        },
      ),
    ).link();
    final data = await mock.ask(
      '{ flat two three ruled users { id grid } }',
    );
    final isRow = isA<List<Object?>>().having((l) => l, 'row', [isA<int>()]);
    expect(data['two'], allOf(isNotEmpty, everyElement(isRow)));
    expect(data['three'], allOf(isNotEmpty, everyElement([isRow])));
    expect(data['ruled'], allOf(isNotEmpty, everyElement(isRow)));
    final users = (data['users']! as List).cast<List<Object?>>();
    expect(
      [for (final [user as Json] in users) user['id']],
      ['User-1', 'User-2'],
    );
    expect(
      (users.first.single! as Json)['grid'],
      everyElement([isA<String>()]),
    );
  });

  test('a connection can hold plain values', () async {
    const schema = '''
      type Query { tags(first: Int): Tags! }
      type Tags { edges: [TagEdge!]! nodes: [String!]! total: Int! }
      type TagEdge { node: String! cursor: String! }
    ''';
    const query = '{ tags { edges { node cursor } nodes total } }';
    final mock = MockApi(schema).link();
    final tags = (await mock.ask(query))['tags']! as Json;
    final nodes = tags['nodes']! as List;
    expect(nodes, allOf(isNotEmpty, everyElement(isA<String>())));
    expect(tags['total'], nodes.length);
    final edges = (tags['edges']! as List).cast<Json>();
    expect([for (final edge in edges) edge['node']], nodes);
    expect(
      await mock.ask('{ tags(first: 1) { nodes total } }'),
      {
        'tags': {
          'nodes': [nodes.first],
          'total': nodes.length,
        },
      },
    );

    final fixed = MockApi(
      schema,
      settings: const MockSettings(
        types: {
          'Query': MockType(
            fields: {
              'tags': {'total': 30},
            },
          ),
        },
      ),
    ).link();
    expect(await fixed.ask(query), {
      'tags': {...tags, 'total': 30},
    });
  });
}
