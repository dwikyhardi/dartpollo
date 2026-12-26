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
}
