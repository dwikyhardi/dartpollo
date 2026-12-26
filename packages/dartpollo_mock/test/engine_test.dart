import 'dart:convert';

import 'package:dartpollo_mock/dartpollo_mock.dart';
import 'package:test/test.dart';

import 'ask.dart';

Matcher _refuses(String message) => throwsA(
  isA<SchemaException>().having((e) => e.message, 'message', message),
);

void main() {
  group('an input default that uses itself', () {
    // The messages of graphql-js.
    for (final (inputs, message) in const [
      (
        'input A { b: A = {} }',
        'The default value of Input Object field A.b references itself.',
      ),
      (
        'input A { x: Int b: [A!] = [{x: 1}] }',
        'The default value of Input Object field A.b references itself.',
      ),
      (
        'input A { b: B = {} } input B { a: A = {} }',
        'The default value of Input Object field A.b references itself via '
            'the default values of: B.a.',
      ),
      (
        'input A { b: B! = {a: {}} } input B { a: A }',
        'The default value of Input Object field A.b references itself.',
      ),
    ]) {
      test('is refused: $inputs', () {
        expect(
          () => Schema.parse('$inputs type Query { f(a: A): Int }'),
          _refuses('Invalid circular reference. $message'),
        );
      });
    }

    test('is fine when the default ends it', () async {
      final mock = MockApi('''
        input A { x: Int = 1 b: A = {b: null} c: C = {} }
        input C { x: Int = 2 }
        type Query { f(a: A): Int! }
      ''').link();
      expect(await mock.ask('{ f(a: {}) }'), contains('f'));
    });
  });

  for (final text in ['1, \$w: T = 2', '1) { f } query(\$w: T = 2', '(']) {
    test('the introspection default $text is refused', () {
      final json = {
        '__schema': {
          'queryType': {'name': 'Query'},
          'types': [
            {
              'kind': 'OBJECT',
              'name': 'Query',
              'fields': [
                {
                  'name': 'f',
                  'type': {'kind': 'SCALAR', 'name': 'Int'},
                  'args': [
                    {
                      'name': 'a',
                      'type': {'kind': 'SCALAR', 'name': 'Int'},
                      'defaultValue': text,
                    },
                  ],
                },
              ],
            },
          ],
        },
      };
      expect(
        () => Schema.parse(jsonEncode(json)),
        _refuses('The default value ${jsonEncode(text)} is not valid GraphQL.'),
      );
    });
  }
}
