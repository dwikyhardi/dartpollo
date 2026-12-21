import 'dart:convert';

import 'package:dartpollo_mock/dartpollo_mock.dart';
import 'package:test/test.dart';

import 'ask.dart';
import 'schema.dart';

/// Requests that try to make the server use much memory or time. Each one fits
/// the default body limit of 256000 bytes. Without limits, their answers or
/// their work grow with the square of their size.
void main() {
  final api = MockApi(shopSchema);
  late MockLink mock;

  setUp(() => mock = api.link());

  /// The answer as JSON text, and how long it took.
  Future<(String, Duration)> send(
    String query, [
    Json variables = const {},
  ]) async {
    expect(
      utf8.encode(jsonEncode({'query': query, 'variables': variables})).length,
      lessThan(256000),
      reason: 'the request must fit the body limit',
    );
    final watch = Stopwatch()..start();
    final reply = await mock.answer(api.read(query), variables: variables);
    return (jsonEncode(reply.result.toJson()), watch.elapsed);
  }

  List<String> messages(String answer) => [
    for (final error in (jsonDecode(answer) as Json)['errors']! as List)
      (error as Json)['message']! as String,
  ];

  // Generous, because other work can slow the computer down. Without the
  // limits these take minutes or run out of memory.
  const fast = Duration(seconds: 10);

  test('an input object with thousands of unknown fields', () async {
    final input = {
      'name': 'a',
      'email': 'a@example.com',
      for (var i = 0; i < 18000; i++) 'k$i': i,
    };
    final (answer, time) = await send(
      r'mutation($i: CreateUserInput!) { createUser(input: $i) { id } }',
      {'i': input},
    );
    expect(answer.length, lessThan(100000));
    expect(time, lessThan(fast));
    final errors = messages(answer);
    expect(errors, hasLength(51));
    expect(errors.last, startsWith('Too many errors processing variables'));
    expect(errors.first.length, lessThan(1000));
  });

  test('the same as a literal in the operation', () async {
    final fields = [for (var i = 0; i < 19000; i++) 'k$i: 1'].join(', ');
    final (answer, time) = await send(
      'mutation { createUser(input: {name: "a", email: "b", $fields}) { id } }',
    );
    expect(answer.length, lessThan(200000));
    expect(time, lessThan(fast));
    final errors = messages(answer);
    expect(errors, hasLength(101));
    expect(errors.last, startsWith('Too many validation errors'));
  });

  test('a long list of wrong values', () async {
    final (answer, time) = await send(
      r'query($ids: [ID!]!) { nodes(ids: $ids) { id } }',
      {'ids': List.filled(40000, true)},
    );
    expect(answer.length, lessThan(100000));
    expect(time, lessThan(fast));
    expect(messages(answer), hasLength(51));
  });

  test('a large value in a message is shortened', () async {
    final (answer, _) = await send(
      r'query($id: Int!) { category(id: $id) { id } }',
      {
        'id': 'x' * 200000,
      },
    );
    expect(answer.length, lessThan(2000));
  });

  test('a large variable repeated by thousands of aliases', () async {
    final aliases = [
      for (var i = 0; i < 2000; i++) 'a$i: user(id: \$id) { id }',
    ].join(' ');
    final (answer, time) = await send('query(\$id: ID) { $aliases }', {
      'id': 'x' * 100000,
    });
    expect(answer.length, lessThan(100000));
    expect(time, lessThan(fast));
    expect(messages(answer).single, contains('larger than 10000000 bytes'));
  });

  test('the same as errors', () async {
    final aliases = [
      for (var i = 0; i < 2000; i++) 'a$i: post(id: \$id) { title }',
    ].join(' ');
    final (answer, time) = await send('query(\$id: ID!) { $aliases }', {
      'id': 'x' * 100000,
    });
    expect(answer.length, lessThan(11000000));
    expect(time, lessThan(fast));
  });

  test('a large value stored by thousands of mutations', () async {
    final aliases = [
      for (var i = 0; i < 4000; i++) 'a$i: updateViewer(name: \$n) { id }',
    ].join(' ');
    final (answer, time) = await send('mutation(\$n: String!) { $aliases }', {
      'n': 'x' * 100000,
    });
    expect(time, lessThan(fast));
    expect(messages(answer).single, contains('fields'));
  });

  test('a large filter compared with every item', () async {
    final aliases = [
      for (var i = 0; i < 2000; i++) 'a$i: posts(filter: \$f) { totalCount }',
    ].join(' ');
    final (answer, time) = await send('query(\$f: PostFilter) { $aliases }', {
      'f': {
        'or': [
          for (var i = 0; i < 5000; i++)
            {
              'likes': {'gt': i},
            },
        ],
      },
    });
    expect(time, lessThan(fast));
    expect(messages(answer).single, contains('fields'));
  });

  test('thousands of fields with the same name', () async {
    final fields = List.filled(20000, 'a: name').join(' ');
    final (answer, time) = await send('{ viewer { $fields } }');
    expect(time, lessThan(fast));
    expect(answer.length, lessThan(100000));
  });

  test('a long alias in many objects', () async {
    final copies = [
      for (var i = 0; i < 1000; i++) 'c$i: users { ...F }',
    ].join(' ');
    final (answer, time) = await send(
      '{ $copies } fragment F on User { ${'a' * 128000}: id }',
    );
    expect(time, lessThan(fast));
    expect(messages(answer).single, contains('larger than 10000000 bytes'));
  });

  test('a long alias in the path of many errors', () async {
    mock.fail(const MockFailure(field: 'User.phone', error: 'No phone'));
    // Each of 10 users has 1000 errors, and each error repeats the alias.
    final phones = [for (var i = 0; i < 1000; i++) 'p$i: phone'].join(' ');
    final (answer, time) = await send(
      '{ ${'a' * 200000}: users { $phones } }',
    );
    expect(time, lessThan(fast));
    expect(messages(answer).single, contains('larger than 10000000 bytes'));
  });

  test('a long chain of fragments', () async {
    const count = 6500;
    final fragments = [
      for (var i = 0; i < count; i++)
        'fragment F$i on Query { ${i + 1 < count ? '...F${i + 1}' : '__typename'} }',
    ].join(' ');
    final (answer, time) = await send('{ ...F0 } $fragments');
    expect(time, lessThan(fast));
    expect(messages(answer).single, contains('nested more than 200 levels'));
  });

  test('fragments may nest 200 levels deep', () async {
    String chain(int count) => [
      for (var i = 0; i < count; i++)
        'fragment F$i on Query { ${i + 1 < count ? '...F${i + 1}' : '__typename'} }',
    ].join(' ');
    final (allowed, _) = await send('{ ...F0 } ${chain(199)}');
    expect(jsonDecode(allowed), {
      'data': {'__typename': 'Query'},
    });
    final (refused, _) = await send('{ ...F0 } ${chain(200)}');
    expect(messages(refused).single, contains('nested more than 200 levels'));
  });

  test('a long fragment cycle that is found many times', () async {
    const count = 6000;
    final back = [for (var i = 0; i < 150; i++) '...F$i'].join(' ');
    final fragments = [
      for (var i = 0; i < count; i++)
        'fragment F$i on Query { ${i + 1 < count ? '...F${i + 1}' : back} }',
    ].join(' ');
    final (answer, time) = await send('{ ...F0 } $fragments');
    expect(time, lessThan(fast));
    expect(messages(answer).single, contains('nested more than 200 levels'));
  });

  test('many operations that use one large fragment', () async {
    final operations = [
      for (var i = 0; i < 2000; i++) 'query Q$i(\$v: Int!) { ...F }',
    ].join(' ');
    final uses = [
      for (var i = 0; i < 5000; i++) 'c$i: category(id: \$v) { id }',
    ].join(' ');
    final (answer, time) = await send(
      '$operations fragment F on Query { $uses }',
    );
    expect(time, lessThan(fast));
    expect(messages(answer).single, contains('too complex'));
  });

  test('a schema file cannot write settings or terminal codes', () {
    final hostile = jsonEncode({
      '__schema': {
        'queryType': {'name': 'Query'},
        'types': [
          {
            'kind': 'OBJECT',
            'name': 'Query',
            'fields': [
              {
                'name':
                    'a\nstateFile: /tmp/x\nserver:\n  host: 0.0.0.0\n\u001b[31m',
                'args': <Object>[],
                'type': {'kind': 'SCALAR', 'name': 'String'},
              },
            ],
            'interfaces': <Object>[],
          },
        ],
        'directives': <Object>[],
      },
    });
    expect(
      () => MockApi(hostile),
      throwsA(
        isA<SchemaException>().having(
          (e) => e.message,
          'message',
          allOf(
            contains(r'"a\nstateFile: /tmp/x'),
            isNot(contains('\n')),
            isNot(contains('\u001b')),
          ),
        ),
      ),
    );
  });
}
