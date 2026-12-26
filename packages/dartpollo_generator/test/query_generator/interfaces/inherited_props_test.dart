import 'package:test/test.dart';

import '../../generate_code.dart';

void main() {
  test('the props of a possible type include the inherited fields', () async {
    final code = await generateCode(
      schema: '''
        type Query { nodeById(id: ID!): Node }
        interface Node { id: ID! }
        type User implements Node { id: ID! username: String! age: Int }
      ''',
      query: r'''
        query Q($id: ID!) {
          nodeById(id: $id) { __typename ...N ... on User { ...U age } }
        }
        fragment N on Node { id }
        fragment U on User { username }
      ''',
    );
    expect(
      declaration(code, r'Q$Query$Node'),
      contains(r'get props => [id, $$typename];'),
    );
    expect(
      declaration(code, r'Q$Query$Node$User'),
      contains('get props => [...super.props, username, age];'),
    );
  });
}
