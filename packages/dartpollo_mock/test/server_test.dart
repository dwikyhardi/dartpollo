@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dartpollo_mock/server.dart';
import 'package:test/test.dart';

import 'ask.dart';
import 'schema.dart';

typedef Reply = ({int status, HttpHeaders headers, String text});

extension on Reply {
  Json get json => jsonDecode(text) as Json;
  Json get data => json['data']! as Json;
  String get error =>
      ((json['errors']! as List).first as Json)['message']! as String;
}

void main() {
  late HttpClient client;
  final running = <MockServer>[];
  final lines = <String>[];

  setUp(() {
    client = HttpClient();
    lines.clear();
  });
  tearDown(() async {
    client.close(force: true);
    for (final server in running) {
      await server.close();
    }
    running.clear();
  });

  Future<MockServer> start({
    MockServerSettings server = const MockServerSettings(),
    MockLimits limits = const MockLimits(),
    List<MockFailure> failures = const [],
    String? token,
  }) async {
    final result = await MockServer.start(
      MockApi(
        shopSchema,
        settings: MockSettings(
          server: server.copyWith(port: 0),
          limits: limits,
          failures: failures,
        ),
      ),
      token: token,
      log: lines.add,
    );
    running.add(result);
    return result;
  }

  Future<Reply> send(
    MockServer server,
    String method,
    String path, {
    Object? body,
    Map<String, String> headers = const {},
  }) async {
    final request = await client.openUrl(
      method,
      Uri.parse('http://127.0.0.1:${server.port}$path'),
    );
    request.followRedirects = false;
    if (body != null) request.headers.set('content-type', 'application/json');
    headers.forEach(request.headers.set);
    if (body != null) request.write(body is String ? body : jsonEncode(body));
    final response = await request.close();
    return (
      status: response.statusCode,
      headers: response.headers,
      text: await utf8.decodeStream(response),
    );
  }

  Future<Reply> ask(
    MockServer server,
    String query, {
    Json? variables,
    Map<String, String> headers = const {},
  }) => send(
    server,
    'POST',
    '/graphql',
    body: {'query': query, 'variables': ?variables},
    headers: headers,
  );

  group('GraphQL', () {
    test('answers POST and GET', () async {
      final server = await start();
      final post = await ask(server, '{ viewer { id } }');
      expect(post.status, 200);
      expect(post.headers.contentType?.mimeType, 'application/json');
      expect(post.data, {
        'viewer': {'id': 'User-1'},
      });
      final query = Uri.encodeQueryComponent(
        r'query Q($id: ID!) { user(id: $id) { id } }',
      );
      final variables = Uri.encodeQueryComponent('{"id":"7"}');
      final get = await send(
        server,
        'GET',
        '/graphql?query=$query&operationName=Q&variables=$variables',
      );
      expect(get.data, {
        'user': {'id': '7'},
      });
      final mutation = await send(
        server,
        'GET',
        '/graphql?query=${Uri.encodeQueryComponent('mutation { deleteUser(id: "1") }')}',
      );
      expect(mutation.status, 405);
    });

    test('explains requests it cannot read', () async {
      final server = await start();
      Future<void> refuses(Object body, int status, String message) async {
        final reply = await send(server, 'POST', '/graphql', body: body);
        expect(reply.status, status);
        expect(reply.error, contains(message));
      }

      await refuses('nope', 400, 'not valid JSON');
      await refuses('[]', 400, 'one operation at a time');
      await refuses('{}', 400, 'There is no "query"');
      await refuses({'query': '{a}', 'variables': 1}, 400, '"variables"');
      await refuses('${'[' * 300}${']' * 300}', 400, 'nested too deeply');
      final type = await send(
        server,
        'POST',
        '/graphql',
        body: 'x',
        headers: {'content-type': 'multipart/form-data'},
      );
      expect(type.status, 400);
      expect(type.error, contains('"boundary"'));
      final text = await send(
        server,
        'POST',
        '/graphql',
        body: '{}',
        headers: {'content-type': 'text/plain'},
      );
      expect(text.status, 415);
      expect((await send(server, 'PUT', '/graphql')).status, 405);
      expect((await send(server, 'GET', '/nope')).status, 404);
    });

    test('uses 400 for invalid operations only with the new type', () async {
      final server = await start();
      expect((await ask(server, '{ nope }')).status, 200);
      final reply = await ask(
        server,
        '{ nope }',
        headers: {'accept': 'application/graphql-response+json'},
      );
      expect(reply.status, 400);
      expect(
        reply.headers.contentType?.mimeType,
        'application/graphql-response+json',
      );
    });

    test('other websites can be allowed', () async {
      const origin = {'origin': 'https://app.example.com'};
      String? allowed(Reply r) =>
          r.headers.value('access-control-allow-origin');

      final open = await start();
      final check = await send(
        open,
        'OPTIONS',
        '/graphql',
        headers: {
          ...origin,
          'access-control-request-headers': 'authorization, content-type',
        },
      );
      expect(check.status, 204);
      expect(allowed(check), '*');
      expect(
        check.headers.value('access-control-allow-headers'),
        'authorization, content-type',
      );
      expect(
        allowed(await ask(open, '{ viewer { id } }', headers: origin)),
        '*',
      );
      final bad = await send(
        open,
        'POST',
        '/graphql',
        body: '{}',
        headers: origin,
      );
      expect((bad.status, allowed(bad)), (400, '*'));

      final some = await start(
        server: const MockServerSettings(origins: ['https://app.example.com']),
      );
      expect(
        allowed(await ask(some, '{ viewer { id } }', headers: origin)),
        'https://app.example.com',
      );
      expect(
        allowed(
          await ask(
            some,
            '{ viewer { id } }',
            headers: {'origin': 'https://other.example.com'},
          ),
        ),
        isNull,
      );
      final none = await start(server: const MockServerSettings(origins: []));
      expect(
        allowed(await ask(none, '{ viewer { id } }', headers: origin)),
        isNull,
      );
    });

    test('failures reach the network', () async {
      final server = await start(
        failures: const [
          MockFailure(operation: 'A', status: 503),
          MockFailure(operation: 'B', timeout: Duration(milliseconds: 50)),
        ],
      );
      final reply = await ask(server, 'query A { viewer { id } }');
      expect(reply.status, 503);
      expect(reply.error, startsWith('HTTP 503'));
      await expectLater(
        ask(server, 'query B { viewer { id } }'),
        throwsA(isA<HttpException>()),
      );
      expect((await ask(server, '{ viewer { id } }')).status, 200);
    });
  });

  group('limits', () {
    test('refuse large bodies, also without a length', () async {
      final server = await start(limits: const MockLimits(bodyBytes: 200));
      expect((await ask(server, '{ viewer { id } }')).status, 200);
      final large = await ask(server, '{ viewer { id } } #${'x' * 300}');
      expect(large.status, 413);
      expect(large.error, contains('200 bytes'));

      final request = await client.postUrl(
        Uri.parse('http://127.0.0.1:${server.port}/graphql'),
      );
      request
        ..headers.set('content-type', 'application/json')
        ..headers.chunkedTransferEncoding = true
        ..write('{"query": "${'x' * 300}"}');
      expect((await request.close()).statusCode, 413);
    });

    test('refuse too many requests of one address', () async {
      final server = await start(
        limits: const MockLimits(requestsPerMinute: 3),
      );
      final replies = [
        for (var i = 0; i < 7; i++)
          (await ask(server, '{ viewer { id } }')).status,
      ];
      // A new minute can start in between, which allows 3 more.
      expect(replies.take(3), [200, 200, 200]);
      expect(replies.last, 429);
      expect((await send(server, 'GET', '/healthz')).status, 200);
    });

    test('refuse too many open requests', () async {
      final server = await start(
        limits: const MockLimits(openRequests: 2),
        failures: const [
          MockFailure(operation: 'Slow', delay: Duration(milliseconds: 400)),
        ],
      );
      const slow = 'query Slow { viewer { id } }';
      final replies = await Future.wait([
        for (var i = 0; i < 5; i++) ask(server, slow),
      ]);
      expect(replies.where((r) => r.status == 200), hasLength(2));
      expect(replies.where((r) => r.status == 503), hasLength(3));
      expect((await ask(server, '{ viewer { id } }')).status, 200);
    });
  });

  group('control page', () {
    Future<Reply> control(
      MockServer server,
      String method,
      String path, {
      Object? body,
      Map<String, String> headers = const {},
    }) => send(
      server,
      method,
      '/control/api/$path',
      body: method == 'GET' ? null : body ?? const <String, Object?>{},
      headers: headers,
    );

    test('is served without outside files', () async {
      final server = await start();
      final root = await send(server, 'GET', '/');
      expect((root.status, root.headers.value('location')), (302, '/control/'));
      final page = await send(server, 'GET', '/control/');
      expect(page.headers.contentType?.mimeType, 'text/html');
      expect(
        page.headers.value('content-security-policy'),
        contains("default-src 'none'"),
      );
      for (final file in ['page.css', 'page.js']) {
        expect(page.text, contains('"$file"'));
        final reply = await send(server, 'GET', '/control/$file');
        expect(reply.status, 200);
        expect(reply.text, isNot(contains('https://')));
      }
      expect((await send(server, 'GET', '/control/nope')).status, 404);
    });

    test('refuses other websites and unknown host names', () async {
      final server = await start();
      final own = 'http://127.0.0.1:${server.port}';
      Future<int> status(
        Map<String, String> headers, [
        String method = 'GET',
      ]) async => (await control(
        server,
        method,
        method == 'GET' ? 'state' : 'reset',
        body: {'what': 'data'},
        headers: headers,
      )).status;

      expect(await status({}), 200);
      expect(await status({'host': 'localhost:${server.port}'}), 200);
      expect(await status({'host': 'evil.example.com'}), 403);
      expect(await status({'host': 'localhost.evil.example.com'}), 403);
      expect(await status({'origin': own}, 'POST'), 200);
      expect(await status({'origin': 'https://evil.example.com'}, 'POST'), 403);
      expect(await status({'origin': 'null'}, 'POST'), 403);
      expect(await status({'origin': 'http://127.0.0.1:1'}, 'POST'), 403);
      expect(await status({'sec-fetch-site': 'cross-site'}), 403);
      expect(
        await status({
          'sec-fetch-site': 'cross-site',
          'sec-fetch-mode': 'navigate',
          'origin': 'https://evil.example.com',
        }, 'POST'),
        403,
      );
      expect(await status({'x-forwarded-for': '203.0.113.9'}), 403);
      // The GraphQL address has no such check: an Android emulator sends this.
      final emulator = await ask(
        server,
        '{ viewer { id } }',
        headers: {'host': '10.0.2.2:4000'},
      );
      expect(emulator.status, 200);
      // No other website may read the control API.
      final reply = await control(
        server,
        'GET',
        'state',
        headers: {'origin': own},
      );
      expect(reply.headers.value('access-control-allow-origin'), isNull);
    });

    test('changes data and failures', () async {
      final server = await start(
        failures: const [
          MockFailure(
            name: 'Slow',
            delay: Duration(seconds: 1),
            enabled: false,
          ),
        ],
      );
      final state = (await control(server, 'GET', 'state')).json;
      expect((state['types']! as List).first, {
        'name': 'User',
        'count': 10,
        'changed': 0,
      });
      final failures =
          (await control(
                server,
                'POST',
                'failures',
                body: {
                  'field': 'User.email',
                  'error': 'No access',
                  'chance': 1,
                },
              )).json['failures']!
              as List;
      expect(failures, hasLength(2));
      expect((await ask(server, '{ viewer { email } }')).error, 'No access');
      await control(
        server,
        'PUT',
        'failure',
        body: {'index': 1, 'enabled': false},
      );
      expect((await ask(server, '{ viewer { email } }')).status, 200);
      expect(
        (await ask(server, '{ viewer { email } }')).json,
        isNot(contains('errors')),
      );
      await control(server, 'DELETE', 'failure', body: {'index': 1});
      final bad = await control(
        server,
        'POST',
        'failures',
        body: {'field': 'User.emal', 'error': 'x'},
      );
      expect(
        (bad.status, bad.error),
        (400, 'Type "User" has no field "emal". Did you mean "email"?'),
      );

      final object = (await control(
        server,
        'GET',
        'object?type=Post&id=Post-2',
      )).json;
      final values = object['values']! as Json;
      final saved = await control(
        server,
        'PUT',
        'object',
        body: {
          'type': 'Post',
          'id': 'Post-2',
          'values': {...values, 'title': 'T'},
        },
      );
      expect(saved.json['changed'], ['title']);
      expect(
        (await ask(
          server,
          '{ post(id: "Post-2") { title author { id } } }',
        )).data,
        {
          'post': {
            'title': 'T',
            'author': {'id': values['author']},
          },
        },
      );
      final wrong = await control(
        server,
        'PUT',
        'object',
        body: {
          'type': 'Post',
          'id': 'Post-2',
          'values': {'likes': 'many'},
        },
      );
      expect(wrong.status, 400);
      expect(wrong.error, contains('Int cannot represent'));
      final created = await control(
        server,
        'POST',
        'objects',
        body: {
          'type': 'User',
          'values': {'name': 'Zed'},
        },
      );
      expect(created.json['id'], 'User-11');
      await control(
        server,
        'DELETE',
        'object',
        body: {'type': 'User', 'id': 'User-3'},
      );
      final list = (await control(
        server,
        'GET',
        'objects?type=User&search=zed',
      )).json;
      expect(list['total'], 1);
      expect(list['deleted'], ['User-3']);
      await control(server, 'POST', 'reset', body: {'what': 'data'});
      expect((await control(server, 'GET', 'state')).json['changes'], 0);
    });

    test('shows requests without variables, messages and headers', () async {
      const secret = 'real-token-123';
      final server = await start();
      await ask(
        server,
        r'query Find($id: Int!) { category(id: $id) { id } }',
        variables: {'id': secret},
        headers: {'authorization': 'Bearer $secret'},
      );
      final reply = await control(server, 'GET', 'requests');
      final request = (reply.json['requests']! as List).single as Json;
      expect(request['operation'], 'Find');
      expect(request['errorCount'], 1);
      expect(request['variables'], isNull);
      expect('${reply.text}$lines', isNot(contains(secret)));

      final open = await start(
        server: const MockServerSettings(logVariables: true),
      );
      await ask(
        open,
        r'query F($id: ID!) { user(id: $id) { id } }',
        variables: {'id': '7'},
      );
      expect(
        (await control(open, 'GET', 'requests')).text,
        contains('{"id":"7"}'),
      );
    });

    test('needs a password when others can reach it', () async {
      for (final settings in const [
        MockServerSettings(host: '0.0.0.0'),
        MockServerSettings(hosts: ['mock.example.com']),
        MockServerSettings(trustProxy: true),
        MockServerSettings(host: '0.0.0.0', demo: true),
      ]) {
        await expectLater(
          start(server: settings),
          throwsA(
            isA<MockServerException>().having(
              (e) => '$e',
              'message',
              contains('DARTPOLLO_MOCK_TOKEN'),
            ),
          ),
        );
      }
      await expectLater(
        start(token: 'short'),
        throwsA(isA<MockServerException>()),
      );

      final server = await start(
        server: const MockServerSettings(
          host: '0.0.0.0',
          hosts: ['mock.example.com'],
        ),
        token: 'long-password',
      );
      Future<Reply> state(Map<String, String> headers) =>
          control(server, 'GET', 'state', headers: headers);
      expect((await state({})).status, 401);
      expect(
        (await state({'authorization': 'Bearer wrong-password'})).status,
        401,
      );
      const right = {'authorization': 'Bearer long-password'};
      expect((await state(right)).status, 200);
      expect((await state({...right, 'host': 'mock.example.com'})).status, 200);
      expect(
        (await state({...right, 'host': 'other.example.com'})).status,
        403,
      );
      expect((await ask(server, '{ viewer { id } }')).status, 200);
      // Behind a proxy with HTTPS the scheme of the origin differs.
      final proxied = await control(
        server,
        'POST',
        'reset',
        body: {'what': 'data'},
        headers: {
          ...right,
          'host': 'mock.example.com',
          'origin': 'https://mock.example.com',
          'x-forwarded-for': '203.0.113.9',
        },
      );
      expect(proxied.status, 200);
      for (var i = 0; i < 12; i++) {
        await state({'authorization': 'Bearer wrong-password'});
      }
      expect(
        (await state({'authorization': 'Bearer wrong-password'})).status,
        429,
      );
    });

    test('a demo separates visitors and protects the settings', () async {
      final server = await start(
        server: const MockServerSettings(demo: true, trustProxy: true),
        token: 'long-password',
      );
      Map<String, String> from(String address) => {
        'x-forwarded-for': '1.1.1.1, $address',
      };
      const rename = 'mutation { updateViewer(name: "Mine") { name } }';
      await ask(server, rename, headers: from('203.0.113.1'));
      Future<Object?> name(String address) async =>
          ((await ask(
                server,
                '{ viewer { name } }',
                headers: from(address),
              )).data['viewer']!
              as Json)['name'];
      expect(await name('203.0.113.1'), 'Mine');
      expect(await name('203.0.113.2'), isNot('Mine'));
      final requests = await control(
        server,
        'GET',
        'requests',
        headers: from('203.0.113.3'),
      );
      expect(requests.json['requests'], isEmpty);

      const failure = {'error': 'x'};
      final visitor = await control(
        server,
        'POST',
        'failures',
        body: failure,
        headers: from('203.0.113.1'),
      );
      expect(visitor.status, 403);
      final owner = await control(
        server,
        'POST',
        'failures',
        body: failure,
        headers: {
          ...from('203.0.113.9'),
          'authorization': 'Bearer long-password',
        },
      );
      expect(owner.status, 200);
      expect(
        (await ask(
          server,
          '{ viewer { name } }',
          headers: from('203.0.113.2'),
        )).error,
        'x',
      );

      final local = await start(
        server: const MockServerSettings(demo: true, visitorChanges: false),
      );
      expect(
        (await control(local, 'POST', 'failures', body: failure)).status,
        403,
      );
      expect(
        (await control(local, 'POST', 'reset', body: {'what': 'data'})).status,
        403,
      );
      await ask(local, rename);
      expect(
        (await ask(local, '{ viewer { name } }')).data,
        isNot({
          'viewer': {'name': 'Mine'},
        }),
      );
    });
  });

  group('data file', () {
    late Directory folder;
    setUp(() => folder = Directory.systemTemp.createTempSync('mock'));
    tearDown(() => folder.deleteSync(recursive: true));

    test('keeps changes over a restart', () async {
      final settings = MockServerSettings(
        stateFile: '${folder.path}/data.json',
      );
      final first = await start(server: settings);
      await ask(first, 'mutation { updateViewer(name: "Kept") { id } }');
      await first.close();
      final second = await start(server: settings);
      expect((await ask(second, '{ viewer { name } }')).data, {
        'viewer': {'name': 'Kept'},
      });
    });

    test('a broken file is kept and reported', () async {
      final file = File('${folder.path}/data.json')..writeAsStringSync('{"a":');
      final server = await start(
        server: MockServerSettings(stateFile: file.path),
      );
      expect(lines.single, contains('the data starts empty'));
      expect(File('${file.path}.broken').readAsStringSync(), '{"a":');
      expect((await ask(server, '{ viewer { id } }')).status, 200);
    });
  });
}
