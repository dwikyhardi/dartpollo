import 'package:dartpollo_mock/dartpollo_mock.dart';
import 'package:test/test.dart';

import 'ask.dart';

void main() {
  test('a custom function for the ID gets the name of the field', () {
    final mock = MockApi(
      'type Query { users: [User!]! } type User { id: ID! }',
      settings: MockSettings(
        types: {
          'User': MockType(
            count: 2,
            fields: {
              'id': MockValue.custom(
                (f) => '${f.typeName}.${f.fieldName}.${f.id}',
              ),
            },
          ),
        },
      ),
    ).link();
    expect(mock.ids('User'), ['User.id.1', 'User.id.2']);
  });

  test('a number between two others stays between them', () async {
    for (final (min, max, digits) in const [
      (0.001, 0.002, 3),
      (0.0000001, 0.0000009, 7),
      (1e-30, 2e-30, 30),
      (0.125, 0.25, 3),
      (0, 0.004, 3),
      (4.5, 80.0, 2),
      (-0.005, -0.001, 3),
    ]) {
      final mock = MockApi(
        'type Query { all: [Rate!]! } type Rate { id: ID! rate: Float! }',
        settings: MockSettings(
          types: {
            'Rate': MockType(fields: {'rate': MockValue.between(min, max)}),
          },
        ),
      ).link();
      final data = await mock.ask('{ all { rate } }');
      for (final rate in (data['all']! as List).cast<Json>()) {
        final value = rate['rate']! as double;
        expect(value, inInclusiveRange(min, max));
        if (digits <= 20) {
          expect(value, double.parse(value.toStringAsFixed(digits)));
        }
      }
    }
  });

  for (final (min, max) in [(0, 0.004), (0.0, 0.005), (-6.2088, -6.1751)]) {
    test('numbers between $min and $max differ', () async {
      final mock = MockApi(
        'type Query { all: [Rate!]! } type Rate { id: ID! rate: Float! }',
        settings: MockSettings(
          types: {
            'Rate': MockType(
              count: 40,
              fields: {'rate': MockValue.between(min, max)},
            ),
          },
        ),
      ).link();
      final data = await mock.ask('{ all { rate } }');
      final rates = {
        for (final rate in (data['all']! as List).cast<Json>()) rate['rate'],
      };
      expect(rates.length, greaterThan(3));
      expect(rates, everyElement(inInclusiveRange(min, max)));
    });
  }

  test('a number between two others has two decimals when they fit', () async {
    final mock = MockApi(
      'type Query { all: [Rate!]! } type Rate { id: ID! rate: Float! }',
      settings: const MockSettings(
        types: {
          'Rate': MockType(fields: {'rate': MockValue.between(1.125, 9)}),
        },
      ),
    ).link();
    final data = await mock.ask('{ all { rate } }');
    for (final rate in (data['all']! as List).cast<Json>()) {
      final value = rate['rate']! as double;
      expect(value, double.parse(value.toStringAsFixed(2)));
    }
  });

  test('rules inside a fixed list give their value', () async {
    final mock = MockApi(
      '''
        type Query { texts: [String!]! numbers: [Int!]! users: [User!]! }
        type User { id: ID! }
      ''',
      settings: MockSettings(
        types: {
          'Query': MockType(
            fields: {
              'texts': [
                'fixed',
                const MockValue.oneOf(['q']),
                const MockValue.like('email'),
                MockValue.custom((f) => '${f.typeName}.${f.fieldName}'),
              ],
              'numbers': List.filled(8, const MockValue.between(1, 1000)),
              'users': const [
                MockValue.oneOf(['User-3']),
              ],
            },
          ),
        },
      ),
    ).link();
    final data = await mock.ask('{ texts numbers users { id } }');
    expect(data['texts'], ['fixed', 'q', contains('@'), 'Query.texts']);
    expect((data['numbers']! as List).toSet(), hasLength(greaterThan(4)));
    expect(data['users'], [
      {'id': 'User-3'},
    ]);

    final yaml = MockApi(
      'type Query { texts: [String!]! }',
      settings: MockSettings.fromYaml(
        r'types: {Query: {fields: {texts: [{$oneOf: [q]}]}}}',
      ),
    ).link();
    expect(await yaml.ask('{ texts }'), {
      'texts': ['q'],
    });
  });
}
