import 'package:test/test.dart';

import '../../generate_code.dart';

Future<String> _generate(Map<String, String> schemas) => generateCode(
  schema: '',
  query: 'query Q { user { id } }',
  mapping: {'schema': 'schema/*.graphql'},
  assets: {
    for (final MapEntry(:key, :value) in schemas.entries)
      'a|schema/$key.graphql': value,
  },
);

void main() {
  const root = 'schema { query: Root } type Root { user: User }';
  const user = 'type User { id: ID! }';

  for (final (name, schemas) in [
    ('first', {'a': root, 'b': user}),
    ('last', {'b': root, 'a': user}),
  ]) {
    test('a schema can be in several files, the root type $name', () async {
      final code = await _generate(schemas);
      expect(declaration(code, r'Q$Root$User'), contains('late String id;'));
    });
  }

  test('the first file by path counts for a type in two files', () async {
    for (final schemas in [
      {'a': '$root $user', 'b': 'type User { id: Int }'},
      {'b': 'type User { id: Int }', 'a': '$root $user'},
    ]) {
      final code = await _generate(schemas);
      expect(declaration(code, r'Q$Root$User'), contains('late String id;'));
    }
  });
}
