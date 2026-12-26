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
}
