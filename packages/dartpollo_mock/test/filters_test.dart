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
}
