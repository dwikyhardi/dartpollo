import 'package:dartpollo_mock/dartpollo_mock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:gql/language.dart';
import 'package:gql_exec/gql_exec.dart';
import 'package:gql_link/gql_link.dart';
import 'package:test/test.dart';

import 'ask.dart';
import 'schema.dart';

void main() {
  final api = MockApi(shopSchema);
  late MockLink mock;

  setUp(() => mock = api.link());

  Future<Response> send(String query, [Json variables = const {}]) => mock
      .request(
        Request(
          operation: Operation(document: parseString(query)),
          variables: variables,
        ),
      )
      .first;

  test('a field error leaves the other data', () async {
    mock.fail(
      const MockFailure(
        field: 'User.phone',
        error: 'No access',
        code: 'DENIED',
      ),
    );
    final response = await send('query Me { viewer { id phone } }');
    expect(response.data, {
      'viewer': {'id': 'User-1', 'phone': null},
    });
    expect(response.errors!.single.message, 'No access');
    expect(response.errors!.single.path, ['viewer', 'phone']);
    expect(response.errors!.single.extensions, {'code': 'DENIED'});
    expect(mock.requests.single.failures, ['User.phone: error "No access"']);
  });

  test('an operation error has no data, or data when partial', () async {
    mock.fail(const MockFailure(operation: 'Me', error: 'Broken'));
    final broken = await send('query Me { viewer { id } }');
    expect(broken.data, isNull);
    expect(broken.errors!.single.message, 'Broken');
    expect((await send('query Other { viewer { id } }')).errors, isNull);

    mock
      ..useFailures(const [])
      ..fail(const MockFailure(error: 'Partly', partial: true));
    final partial = await send('query Me { viewer { id } }');
    expect(partial.data, isNotNull);
    expect(partial.errors!.single.message, 'Partly');
  });

  test('HTTP errors and timeouts are link exceptions', () async {
    mock.fail(const MockFailure(operation: 'Me', status: 503));
    await expectLater(
      send('query Me { viewer { id } }'),
      throwsA(
        isA<ServerException>().having((e) => e.statusCode, 'status', 503),
      ),
    );
    mock
      ..useFailures(const [])
      ..fail(const MockFailure(timeout: Duration(seconds: 30)));
    fakeAsync((async) {
      Object? error;
      send('{ viewer { id } }').catchError((Object e) {
        error = e;
        return const Response(response: {});
      });
      async.elapse(const Duration(seconds: 29));
      expect(error, isNull);
      async.elapse(const Duration(seconds: 2));
      expect(error, isA<MockTimeoutException>());
    });
    expect(mock.requests.last.status, 0);
  });

  test('a failed mutation changes nothing', () async {
    mock.fail(const MockFailure(operation: 'Rename', error: 'Broken'));
    await send('mutation Rename { updateViewer(name: "X") { id } }');
    expect(mock.store.changed, isEmpty);
  });

  test('empty lists keep the shape of the list', () async {
    mock.fail(const MockFailure(empty: true));
    final data = await mock.ask('''
      { users { id } userPage { items { id } total hasMore }
        posts { nodes { id } edges { cursor } totalCount pageInfo { hasNextPage endCursor } }
        viewer { id tags: friends { id } } }
    ''');
    expect(data, {
      'users': <Object?>[],
      'userPage': {'items': <Object?>[], 'total': 0, 'hasMore': false},
      'posts': {
        'nodes': <Object?>[],
        'edges': <Object?>[],
        'totalCount': 0,
        'pageInfo': {'hasNextPage': false, 'endCursor': null},
      },
      'viewer': {'id': 'User-1', 'tags': <Object?>[]},
    });
  });

  test('null works on fields and operations', () async {
    mock.fail(const MockFailure(field: 'address', isNull: true));
    expect(await mock.ask('{ viewer { address { city } } }'), {
      'viewer': {'address': null},
    });
    mock.fail(const MockFailure(operation: 'One', isNull: true));
    expect(await mock.ask('query One { post(id: "1") { id } }'), {
      'post': null,
    });
  });

  test('the longest delay of an operation counts', () {
    mock
      ..fail(const MockFailure(delay: Duration(seconds: 1)))
      ..fail(const MockFailure(field: 'name', delay: Duration(seconds: 3)));
    fakeAsync((async) {
      var done = false;
      send('{ users { name } }').then((_) => done = true);
      async.elapse(const Duration(milliseconds: 2900));
      expect(done, isFalse);
      async.elapse(const Duration(milliseconds: 200));
      expect(done, isTrue);
    });
  });

  test('a chance follows the seed', () async {
    Future<List<bool>> run(MockApi api) async {
      final link = api.link()
        ..fail(const MockFailure(operation: 'Me', error: 'x', chance: 0.3));
      return [
        for (var i = 0; i < 200; i++)
          (await link.errors('query Me { viewer { id } }')).isNotEmpty,
      ];
    }

    final first = await run(api);
    expect(await run(api), first);
    expect(first.where((failed) => failed).length, inInclusiveRange(40, 80));
    final other = MockApi(shopSchema, settings: const MockSettings(seed: 9));
    expect(await run(other), isNot(first));
  });

  test('a failure that cannot work is refused', () {
    void refuses(MockFailure failure, String message) => expect(
      () => mock.fail(failure),
      throwsA(
        isA<MockSettingsException>().having(
          (e) => '$e',
          'message',
          contains(message),
        ),
      ),
    );
    refuses(const MockFailure(), 'A failure needs');
    refuses(const MockFailure(error: 'x', status: 500), 'cannot be combined');
    refuses(const MockFailure(field: 'name', status: 500), 'whole operation');
    refuses(const MockFailure(error: 'x', chance: 2), '"chance"');
    refuses(const MockFailure(field: 'User.name', empty: true), 'not a list');
    refuses(
      const MockFailure(field: 'nam', error: 'x'),
      'Did you mean "name"',
    );
  });

  test('subscriptions are refused with a reason', () async {
    expect(await mock.errors('subscription { postAdded { id } }'), [
      startsWith('Subscriptions are not supported by this mock server.'),
    ]);
  });

  test('requests can be checked, and links do not share anything', () async {
    await send(r'query Find($id: ID!) { user(id: $id) { id } }', {'id': '7'});
    await send('mutation { updateViewer(name: "X") { id } }');
    expect(mock.requests.map((r) => '$r'), [
      'query Find',
      'mutation (updateViewer)',
    ]);
    expect(mock.requestsOf('Find').single.variables, {'id': '7'});
    final other = api.link();
    expect(other.requests, isEmpty);
    expect(other.store.changed, isEmpty);
    mock.reset();
    expect(mock.requests, isEmpty);
    expect(mock.store.changed, isEmpty);
  });

  group('a value that JSON cannot hold is an error', () {
    for (final (name, value) in [
      ('a set', {1, 2}),
      ('a date in a map', {'at': DateTime(2025)}),
      ('not a number', double.nan),
    ]) {
      test(name, () async {
        mock = MockApi(
          'scalar X type Query { x: X! }',
          settings: MockSettings(
            types: {
              'Query': MockType(fields: {'x': MockValue.custom((_) => value)}),
            },
          ),
        ).link();
        final response = await send('{ x }');
        expect(response.data, isNull);
        expect(
          response.errors!.single.message,
          startsWith('A value cannot be sent as JSON: '),
        );
      });
    }
  });

  group('a cancelled request ends quietly', () {
    for (final failure in const [
      MockFailure(timeout: Duration(seconds: 10)),
      MockFailure(delay: Duration(seconds: 10), status: 500),
      MockFailure(delay: Duration(seconds: 10)),
    ]) {
      test(failure.effect, () async {
        final clock = FakeAsync();
        final events = <Object?>[];
        final cancelled = clock.run((_) {
          mock.fail(failure);
          final operation = Operation(document: parseString('{ __typename }'));
          final subscription = mock
              .request(Request(operation: operation))
              .listen(events.add, onError: events.add);
          clock.elapse(const Duration(seconds: 1));
          return subscription.cancel();
        });
        await cancelled.timeout(const Duration(seconds: 5));
        clock.elapse(const Duration(minutes: 1));
        expect(events, isEmpty);
      });
    }
  });

  test('times follow the clock of the test', () {
    fakeAsync((async) {
      mock.fail(const MockFailure(timeout: Duration(seconds: 10)));
      Object? error;
      send('{ viewer { id } }').then<void>(
        (_) {},
        onError: (Object e) => error = e,
      );
      async.elapse(const Duration(seconds: 10));
      expect(
        error,
        isA<MockTimeoutException>().having(
          (e) => e.after,
          'after',
          const Duration(seconds: 10),
        ),
      );
      expect(
        mock.requests.single.duration,
        greaterThanOrEqualTo(const Duration(seconds: 10)),
      );
    });
  });
}
