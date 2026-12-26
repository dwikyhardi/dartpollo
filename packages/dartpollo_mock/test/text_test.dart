import 'package:dartpollo_mock/dartpollo_mock.dart';
import 'package:test/test.dart';

import 'ask.dart';

/// An escaped backslash followed by `u0041` is not a Unicode escape, so this
/// text is `\u0041`, not `A`.
const _text = r'"\\u0041"';

void main() {
  final mock = MockApi('''
    type Query {
      a(text: String = $_text): A
    }
    $_text
    type A { x: Int }
  ''').link();

  test(
    'text in an operation has the value the GraphQL spec gives it',
    () async {
      expect(await mock.ask('{ __type(name: $_text) { name } }'), {
        '__type': null,
      });
      expect(await mock.ask('{ __type(name: "\\u0041") { name } }'), {
        '__type': {'name': 'A'},
      });
    },
  );

  test('text in a schema has the value the GraphQL spec gives it', () async {
    expect(
      await mock.ask('''
        {
          type: __type(name: "A") { description }
          query: __type(name: "Query") { fields { args { defaultValue } } }
        }
      '''),
      {
        'type': {'description': r'\u0041'},
        'query': {
          'fields': [
            {
              'args': [
                {'defaultValue': _text},
              ],
            },
          ],
        },
      },
    );
  });

  test('an escaped backslash does not move the position of an error', () {
    expect(
      () => MockApi(r'type Query { "\\ and \\" a: Int a: Int }'),
      throwsA(
        isA<SchemaException>().having(
          (e) => e.message,
          'message',
          contains(':1:33: '),
        ),
      ),
    );
  });
}
