@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dartpollo_mock/server.dart';
import 'package:dartpollo_mock/src/server/guard.dart';
import 'package:gql/ast.dart';
import 'package:gql/language.dart';
import 'package:gql_exec/gql_exec.dart';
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
      // Some clients send every parameter, also the empty ones.
      final empty = await send(
        server,
        'GET',
        '/graphql?query=%7B__typename%7D&operationName=&variables=',
      );
      expect(empty.status, 200);
      expect(empty.data, {'__typename': 'Query'});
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

      final open = await start(
        server: const MockServerSettings(origins: ['*']),
      );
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
      final other = await ask(
        some,
        '{ viewer { id } }',
        headers: {'origin': 'https://other.example.com'},
      );
      expect((other.status, allowed(other)), (403, null));
      final none = await start();
      expect(
        (await ask(none, '{ viewer { id } }', headers: origin)).status,
        403,
      );

      // A web app that a phone opens from this computer, as the docs show.
      final network = await start(
        server: const MockServerSettings(
          origins: ['localhost', '127.0.0.1', '[::1]', '192.168.1.20'],
        ),
      );
      Future<int> from(String origin) async => (await ask(
        network,
        '{ viewer { id } }',
        headers: {'origin': origin},
      )).status;
      expect(await from('http://192.168.1.20:3000'), 200);
      expect(await from('http://localhost:8080'), 200);
      expect(await from('http://192.168.1.21:3000'), 403);
    });

    test('only pages on this computer may use it by default', () async {
      final server = await start();
      Future<int> status(
        Map<String, String> headers, {
        String query = '{ viewer { id } }',
        String type = 'application/json',
      }) async {
        final request = await client.postUrl(
          Uri.parse('http://127.0.0.1:${server.port}/graphql'),
        );
        request.headers.set('content-type', type);
        headers.forEach(request.headers.set);
        request.write(jsonEncode({'query': query}));
        final response = await request.close();
        await response.drain<void>();
        return response.statusCode;
      }

      for (final origin in [
        'http://localhost:3000',
        'https://localhost',
        'http://127.0.0.1:8080',
        'http://[::1]:5173',
        'http://127.0.0.1:${server.port}',
      ]) {
        expect(await status({'origin': origin}), 200, reason: origin);
      }
      expect(await status({}), 200);
      expect(await status({'sec-fetch-site': 'same-site'}), 200);
      // A page elsewhere can send plain text without asking first, so the
      // request must not run at all.
      const delete = 'mutation { deleteUser(id: "User-2") }';
      for (final headers in [
        {'origin': 'https://evil.example.com'},
        {'origin': 'http://localhost.evil.example.com'},
        {'origin': 'null'},
        {'sec-fetch-site': 'cross-site'},
      ]) {
        for (final type in ['text/plain', 'application/json']) {
          expect(await status(headers, query: delete, type: type), 403);
        }
      }
      final data = (await ask(server, '{ user(id: "User-2") { id } }')).data;
      expect(data['user'], isNotNull, reason: 'refused requests did nothing');
      expect(lines.where((l) => l.contains('Refused')), isNotEmpty);
      final preflight = await send(
        server,
        'OPTIONS',
        '/graphql',
        headers: {'origin': 'https://evil.example.com'},
      );
      expect(preflight.status, 403);
    });

    test('refuses names that a website can point at this computer', () async {
      final server = await start();
      final port = server.port;
      // A website can point its own name at 127.0.0.1 (DNS rebinding). The
      // browser then sends that name, and the page counts as the server's own.
      const introspection = '{ __schema { queryType { name } } }';
      const delete = 'mutation { deleteUser(id: "User-2") }';
      final query = Uri.encodeQueryComponent(introspection);
      for (final name in ['rebind.test:4795', 'rebind.example:4790']) {
        final page = {'host': name, 'origin': 'http://$name'};
        final get = await send(
          server,
          'GET',
          '/graphql?query=$query',
          headers: page,
        );
        expect(get.status, 403, reason: name);
        expect(get.error, contains('http://127.0.0.1:$port/graphql'));
        expect(get.error, contains('--lan'));
        expect((await ask(server, introspection, headers: page)).status, 403);
        expect((await ask(server, delete, headers: page)).status, 403);
        // Also without a browser.
        expect(
          (await ask(server, introspection, headers: {'host': name})).status,
          403,
        );
      }
      final data = (await ask(server, '{ user(id: "User-2") { id } }')).data;
      expect(data['user'], isNotNull, reason: 'refused requests did nothing');
      expect(server.link!.store.changed, isEmpty);
      for (final name in [
        'evillocalhost',
        'localhost.evil.test',
        '0.0.0.0',
        '192.168.1.5',
        // The network's DNS answers this name, so a website can point it here.
        'host.docker.internal',
      ]) {
        final reply = await ask(
          server,
          introspection,
          headers: {'host': '$name:$port'},
        );
        expect(reply.status, 403, reason: name);
      }
      final docker = {
        'host': 'host.docker.internal:$port',
        'origin': 'http://host.docker.internal:$port',
      };
      for (final (method, path, body) in [
        ('GET', '/control/api/state', null),
        ('POST', '/control/api/failures', {'error': 'Rebound'}),
        ('POST', '/control/api/reset', {'what': 'data'}),
      ]) {
        final reply = await send(
          server,
          method,
          path,
          body: body,
          headers: docker,
        );
        expect(reply.status, 403, reason: path);
      }
      expect(server.failures, isEmpty);
      // Two Host headers: the server reads the last one, and checks that.
      final socket = await Socket.connect(InternetAddress.loopbackIPv4, port);
      socket.write(
        'GET /graphql?query=$query HTTP/1.1\r\nHost: localhost:$port\r\n'
        'Host: rebind.test:$port\r\nConnection: close\r\n\r\n',
      );
      expect(await utf8.decodeStream(socket), startsWith('HTTP/1.1 403'));
      final preflight = await send(
        server,
        'OPTIONS',
        '/graphql',
        headers: {
          'host': 'rebind.test:4795',
          'origin': 'http://rebind.test:4795',
        },
      );
      expect(preflight.status, 403);

      for (final name in [
        '127.0.0.1:$port',
        'localhost:$port',
        'app.localhost:$port',
        '[::1]:$port',
        // The Android and Genymotion emulators.
        '10.0.2.2:4000',
        '10.0.3.2:$port',
      ]) {
        final reply = await ask(
          server,
          introspection,
          headers: {'host': name},
        );
        expect(reply.status, 200, reason: name);
      }
      // A web app on this computer.
      final app = await ask(
        server,
        introspection,
        headers: {'host': 'localhost:$port', 'origin': 'http://localhost:3000'},
      );
      expect(app.status, 200);
      expect(
        app.headers.value('access-control-allow-origin'),
        'http://localhost:3000',
      );
    });

    test('allowedHosts adds names of your own', () async {
      final server = await start(
        server: const MockServerSettings(
          allowedHosts: [
            'Shop.test',
            '.dev.example.test',
            'host.docker.internal',
          ],
        ),
      );
      final port = server.port;
      Future<Reply> named(String name, [String path = '/graphql']) => send(
        server,
        path == '/graphql' ? 'POST' : 'GET',
        path,
        body: path == '/graphql' ? {'query': '{ __typename }'} : null,
        headers: {'host': '$name:$port'},
      );

      for (final name in [
        'shop.test',
        'SHOP.TEST',
        'dev.example.test',
        'api.dev.example.test',
        // The Genymotion emulator.
        '10.0.3.2',
      ]) {
        expect((await named(name)).status, 200, reason: name);
      }
      // Without a leading dot, names under it are not allowed.
      final under = await named('api.shop.test');
      expect(under.status, 403);
      expect(under.error, contains('--allow-host'));
      expect((await named('xdev.example.test')).status, 403);
      // Other names are still refused, also on the control page.
      expect((await named('rebind.test')).status, 403);
      expect((await named('rebind.test', '/control/api/state')).status, 403);
      expect((await named('shop.test', '/control/api/state')).status, 200);
      // Docker containers, when the user allows their name.
      expect((await named('host.docker.internal')).status, 200);
      expect(
        (await named('host.docker.internal', '/control/api/state')).status,
        200,
      );
    });

    test('allowedHosts never allows every name', () async {
      for (final names in [
        ['*'],
        [''],
        ['.com'],
        ['shop.test:8080'],
      ]) {
        await expectLater(
          MockServer.startWithoutSchema(
            MockServerSettings(port: 0, allowedHosts: names),
            folder: '.',
            saveSchema: (_, _) => '',
          ),
          throwsA(
            isA<MockServerException>().having(
              (e) => e.message,
              'message',
              contains('cannot be in "allowedHosts"'),
            ),
          ),
          reason: '$names',
        );
        expect(
          () => MockApi(
            shopSchema,
            settings: MockSettings(
              server: MockServerSettings(allowedHosts: names),
            ),
          ),
          throwsA(isA<MockSettingsException>()),
          reason: '$names',
        );
      }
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
      final server = await start(limits: const MockLimits(requestBytes: 200));
      expect((await ask(server, '{ viewer { id } }')).status, 200);
      final large = await ask(server, '{ viewer { id } } #${'x' * 300}');
      expect(large.status, 413);
      expect(large.error, contains('200 bytes'));
      expect(large.error, contains('requestBytes'));

      final request = await client.postUrl(
        Uri.parse('http://127.0.0.1:${server.port}/graphql'),
      );
      request
        ..headers.set('content-type', 'application/json')
        ..headers.chunkedTransferEncoding = true
        ..write('{"query": "${'x' * 300}"}');
      final response = await request.close();
      expect(response.statusCode, 413);
      expect(await utf8.decodeStream(response), contains('requestBytes'));
      expect((await ask(server, '{ viewer { id } }')).status, 200);
    });

    test('refuse addresses that are not UTF-8', () async {
      final server = await start();
      for (final path in [
        '/graphql?query=%FF%FE',
        '/control/api/requests?after=%FF',
      ]) {
        final reply = await send(server, 'GET', path);
        expect(reply.status, 400, reason: path);
        expect(reply.error, contains('UTF-8'));
      }
      expect(lines.where((l) => l.contains('Unexpected')), isEmpty);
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
      // The emulators need only GraphQL.
      expect(await status({'host': '10.0.2.2:${server.port}'}), 403);
      expect(await status({'host': '10.0.3.2:${server.port}'}), 403);
      expect(await status({'host': 'app.localhost:${server.port}'}), 200);
      expect(await status({'host': '[::1]:${server.port}'}), 200);
      final rebound = await control(
        server,
        'GET',
        'state',
        headers: {'host': 'rebind.test:${server.port}'},
      );
      expect(rebound.status, 403);
      expect(
        rebound.error,
        contains('http://127.0.0.1:${server.port}/control/'),
      );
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
      expect(
        (await ask(server, '{ viewer { email } }')).json,
        isNot(contains('errors')),
      );
      final left = await control(
        server,
        'DELETE',
        'failure',
        body: {'index': 1},
      );
      expect(
        (left.json['failures']! as List).single,
        containsPair('name', 'Slow'),
      );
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
      expect((created.json['id'], created.json['isNew']), ('User-11', true));
      expect(object['isNew'], isFalse);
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

    test('a page with an old failure list changes nothing', () async {
      const a = MockFailure(name: 'A', error: 'a', chance: 1);
      const b = MockFailure(name: 'B', error: 'b');
      final server = await start(failures: const [a, b]);
      Future<List<Object?>> list() async =>
          (await control(server, 'GET', 'state')).json['failures']!
              as List<Object?>;
      final seen = (await list())[1]! as Json;
      final reloaded = MockApi(
        shopSchema,
        settings: const MockSettings(
          failures: [
            MockFailure(name: 'New', error: 'n'),
            a,
            b,
          ],
        ),
      );
      await server.useApi(reloaded);
      final before = await list();
      for (final (method, body) in [
        ('DELETE', {'index': 1, 'failure': seen}),
        ('PUT', {'index': 1, 'failure': seen, 'enabled': false}),
      ]) {
        final reply = await control(server, method, 'failure', body: body);
        expect(reply.status, 409);
        expect(reply.error, contains('has changed'));
        expect(await list(), before);
      }
      final removed = await control(
        server,
        'DELETE',
        'failure',
        body: {'index': 2, 'failure': before[2]},
      );
      expect(removed.json['failures'], before.sublist(0, 2));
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

    test('a file that cannot be read or kept stops the start', () async {
      final file = File('${folder.path}/data.json')..writeAsStringSync('{"a":');
      // Nothing can be copied to the name of a folder.
      Directory('${file.path}.broken').createSync();
      final free = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = free.port;
      await free.close();
      await expectLater(
        MockServer.start(
          MockApi(
            shopSchema,
            settings: MockSettings(
              server: MockServerSettings(port: port, stateFile: file.path),
            ),
          ),
        ),
        throwsA(
          isA<MockServerException>().having(
            (e) => e.message,
            'message',
            contains(file.path),
          ),
        ),
      );
      expect(file.readAsStringSync(), '{"a":');
      // The server that did not start gives its port back.
      await (await ServerSocket.bind(
        InternetAddress.loopbackIPv4,
        port,
      )).close();
    });

    test('saves a change that arrives while the file is written', () async {
      final file = File('${folder.path}/data.json');
      final server = await start(
        server: MockServerSettings(stateFile: file.path),
      );
      // Large, so that writing takes a while.
      server.link!.update('User', 'User-1', {'name': 'x' * 30000000});
      final next = File('${file.path}.new');
      final watch = Stopwatch()..start();
      while (!next.existsSync() && watch.elapsed.inSeconds < 20) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      expect(file.existsSync(), isFalse, reason: 'It is still being written.');
      server.link!.update('User', 'User-1', {'name': 'Late'});
      watch.reset();
      while (watch.elapsed.inSeconds < 10 &&
          !(file.existsSync() && file.lengthSync() < 1000)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(file.lengthSync(), lessThan(1000));
      expect(file.readAsStringSync(), contains('Late'));
    });

    test('saves the other changes when a number is too large', () async {
      final file = File('${folder.path}/data.json');
      final server = await start(
        server: MockServerSettings(stateFile: file.path),
      );
      server.link!
        ..update('User', 'User-1', {'name': 'Kept'})
        ..update('Post', 'Post-1', {'total': double.infinity});
      await server.close();
      expect(file.readAsStringSync(), contains('Kept'));
    });

    test('saves an object that has toJson', () async {
      final file = File('${folder.path}/data.json');
      final server = await MockServer.start(
        MockApi(
          'scalar Name type User { id: ID! name: Name } type Query { me: User }',
          settings: MockSettings(
            server: MockServerSettings(port: 0, stateFile: file.path),
          ),
        ),
        log: lines.add,
      );
      server.link!.update('User', 'User-1', {'name': _Name()});
      await server.close();
      expect(file.readAsStringSync(), contains('{"first":"Ada"}'));
    });

    test('tries a failed write again on close', () async {
      final file = File('${folder.path}/later/data.json');
      final server = await start(
        server: MockServerSettings(stateFile: file.path),
      );
      server.link!.update('User', 'User-1', {'name': 'Kept'});
      final watch = Stopwatch()..start();
      while (lines.isEmpty && watch.elapsed.inSeconds < 10) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(lines.single, startsWith('Cannot save the data'));
      file.parent.createSync();
      await server.close();
      expect(file.readAsStringSync(), contains('Kept'));
    });

    test('takes the last of two schemas that arrive together', () async {
      final file = File('${folder.path}/data.json')..writeAsStringSync('{}');
      final server = await MockServer.startWithoutSchema(
        MockServerSettings(stateFile: file.path),
        folder: folder.path,
        saveSchema: (name, text) => name,
      );
      running.add(server);
      final last = MockApi('type Query { last: Int }');
      await Future.wait([
        server.useApi(MockApi('type Query { first: Int }')),
        server.useApi(last),
      ]);
      expect(server.api, last);
    });
  });

  group('only this computer', () {
    Future<MockServer> listen(MockServerSettings settings) async {
      final server = await MockServer.start(
        MockApi(shopSchema, settings: MockSettings(server: settings)),
      );
      running.add(server);
      return server;
    }

    Future<int> status(String host, int port) async {
      final request = await client.postUrl(
        Uri.parse('http://$host:$port/graphql'),
      );
      request
        ..headers.contentType = ContentType.json
        ..write('{"query": "{ __typename }"}');
      final response = await request.close();
      await response.drain<void>();
      return response.statusCode;
    }

    test('listens on 127.0.0.1 and ::1 with the same port', () async {
      final server = await listen(const MockServerSettings(port: 0));
      expect(await status('127.0.0.1', server.port), 200);
      try {
        await (await ServerSocket.bind(
          InternetAddress.loopbackIPv6,
          0,
        )).close();
      } on SocketException {
        markTestSkipped('This computer has no IPv6.');
        return;
      }
      expect(await status('[::1]', server.port), 200);
    });

    test('takes the next port when none is chosen', () async {
      final first = await listen(const MockServerSettings());
      final second = await listen(const MockServerSettings());
      expect(second.port, isNot(first.port));
      expect(await status('127.0.0.1', second.port), 200);
      await expectLater(
        listen(MockServerSettings(port: first.port)),
        throwsA(
          isA<MockServerException>().having(
            (e) => e.message,
            'message',
            contains('--port ${first.port + 1}'),
          ),
        ),
      );
      // Another program on all addresses keeps its requests.
      final other = await ServerSocket.bind(InternetAddress.anyIPv4, 0);
      addTearDown(other.close);
      await expectLater(
        listen(MockServerSettings(port: other.port)),
        throwsA(isA<MockServerException>()),
      );
    });

    test('lan lets pages on the network addresses in', () async {
      final server = await listen(const MockServerSettings(port: 0, lan: true));
      expect(await status('127.0.0.1', server.port), 200);
      final state = await send(server, 'GET', '/control/api/state');
      expect(state.json['lan'], isTrue);
      final phone = server.networkAddresses.firstOrNull;
      if (phone == null) {
        markTestSkipped('This computer has no network address.');
        return;
      }
      expect(await status(phone.host, server.port), 200);
      final page = await ask(
        server,
        '{ viewer { id } }',
        headers: {'origin': 'http://${phone.host}:8080'},
      );
      expect(page.status, 200);
      final name = Platform.localHostname.toLowerCase().split('.').first;
      Future<int> named(String host, String path) async => (await send(
        server,
        path == '/graphql' ? 'POST' : 'GET',
        path,
        body: path == '/graphql' ? {'query': '{ __typename }'} : null,
        headers: {'host': '$host:${server.port}'},
      )).status;

      for (final host in ['$name.local', 'localhost']) {
        expect(await named(host, '/graphql'), 200, reason: host);
      }
      // The network's DNS answers the bare name, so a website can point it
      // here. The control page also refuses the ".local" name.
      expect(await named(name, '/graphql'), 403);
      expect(await named(name, '/control/api/state'), 403);
      expect(await named('$name.local', '/control/api/state'), 403);
      expect(await named('localhost', '/control/api/state'), 200);
      final other = await ask(
        server,
        '{ __typename }',
        headers: {'host': 'rebind.test:${server.port}'},
      );
      expect(other.status, 403);
      expect(other.error, contains('an address that the mock server shows'));
      // The control page can change files, so it does not open with the
      // network address, also on the computer itself.
      final request = await client.getUrl(
        phone.replace(path: '/control/api/state'),
      );
      final control = await request.close();
      expect(control.statusCode, 403);
      expect(
        await utf8.decodeStream(control),
        contains('http://127.0.0.1:${server.port}/control/'),
      );
    });

    test('lan checks the network addresses before it takes a port', () async {
      final phone = [
        for (final face in await NetworkInterface.list())
          for (final address in face.addresses)
            if (address.type == InternetAddressType.IPv4) address,
      ].firstOrNull;
      if (phone == null) {
        markTestSkipped('This computer has no network address.');
        return;
      }
      // Another program on one network address would get the requests of
      // phones.
      final other = await ServerSocket.bind(phone, 0);
      addTearDown(other.close);
      await expectLater(
        listen(MockServerSettings(port: other.port, lan: true)),
        throwsA(isA<MockServerException>()),
      );
    });

    test('lan checks IPv6 network addresses before it takes a port', () async {
      final global = [
        for (final face in await NetworkInterface.list())
          for (final address in face.addresses)
            if (address.type == InternetAddressType.IPv6 &&
                !address.isLinkLocal)
              address,
      ].firstOrNull;
      if (global == null) {
        markTestSkipped('This computer has no global IPv6 address.');
        return;
      }
      // The ".local" name can resolve to this address.
      final other = await ServerSocket.bind(global, 0);
      addTearDown(other.close);
      await expectLater(
        listen(MockServerSettings(port: other.port, lan: true)),
        throwsA(isA<MockServerException>()),
      );
    });

    test('knows loopback addresses and the names of this computer', () {
      for (final address in [
        '127.0.0.1',
        '127.0.0.2',
        '::1',
        '::ffff:127.0.0.1',
      ]) {
        expect(isLoopback(InternetAddress(address)), isTrue, reason: address);
      }
      expect(isLoopback(InternetAddress('192.168.1.5')), isFalse);
      expect(isLoopback(InternetAddress('::ffff:192.168.1.5')), isFalse);
      for (final name in [
        'localhost',
        'app.localhost',
        '127.0.0.1',
        '::1',
        '10.0.2.2',
        '10.0.3.2',
      ]) {
        expect(isLocalName(name), isTrue, reason: name);
        expect(isLoopbackName(name), !name.startsWith('10.'), reason: name);
      }
      for (final name in [
        '',
        'evillocalhost',
        'localhost.evil.test',
        '0.0.0.0',
        '192.168.1.5',
        'docker.internal',
        'host.docker.internal',
      ]) {
        expect(isLocalName(name), isFalse, reason: name);
      }
    });

    test('an origins entry with a port allows only that port', () {
      // Also a default port, which Uri drops.
      expect(allowsOrigin(['http://shop.test:80'], 'http://shop.test'), isTrue);
      expect(
        allowsOrigin(['http://shop.test:80'], 'http://shop.test:8080'),
        isFalse,
      );
      expect(allowsOrigin(['shop.test:443'], 'https://shop.test'), isTrue);
      expect(allowsOrigin(['shop.test:443'], 'http://shop.test'), isFalse);
      expect(allowsOrigin(['[::1]:5173'], 'http://[::1]:5173'), isTrue);
      expect(allowsOrigin(['shop.test'], 'http://shop.test:8080'), isTrue);
    });
  });

  test('MockLink reads text values like the HTTP server', () async {
    // Generated code keeps GraphQL escapes in the value, so printing the
    // document gives the text a real link sends.
    const escaped = r'O\"Brien \\ x\ty';
    const text = 'O"Brien \\ x\ty';
    NameNode name(String value) => NameNode(value: value);
    final viewerName = SelectionSetNode(
      selections: [FieldNode(name: name('name'))],
    );
    final inline = DocumentNode(
      definitions: [
        OperationDefinitionNode(
          type: OperationType.mutation,
          name: name('Inline'),
          selectionSet: SelectionSetNode(
            selections: [
              FieldNode(
                name: name('updateViewer'),
                arguments: [
                  ArgumentNode(
                    name: name('name'),
                    value: const StringValueNode(
                      value: escaped,
                      isBlock: false,
                    ),
                  ),
                ],
                selectionSet: viewerName,
              ),
            ],
          ),
        ),
      ],
    );
    final byDefault = DocumentNode(
      definitions: [
        OperationDefinitionNode(
          type: OperationType.mutation,
          name: name('ByDefault'),
          variableDefinitions: [
            VariableDefinitionNode(
              variable: VariableNode(name: name('name')),
              type: NamedTypeNode(name: name('String'), isNonNull: true),
              defaultValue: const DefaultValueNode(
                value: StringValueNode(value: escaped, isBlock: false),
              ),
            ),
          ],
          selectionSet: SelectionSetNode(
            selections: [
              FieldNode(
                name: name('updateViewer'),
                arguments: [
                  ArgumentNode(
                    name: name('name'),
                    value: VariableNode(name: name('name')),
                  ),
                ],
                selectionSet: viewerName,
              ),
            ],
          ),
        ),
      ],
    );
    final server = await start();
    for (final document in [inline, byDefault]) {
      final link = MockApi(shopSchema).link();
      final response = await link
          .request(Request(operation: Operation(document: document)))
          .first;
      expect(response.errors, isNull);
      expect(response.data, {
        'updateViewer': {'name': text},
      });
      final reply = await ask(server, printNode(document));
      expect(reply.data, response.data);
      expect(
        link.store.valuesOf('User', 'User-1'),
        server.link!.store.valuesOf('User', 'User-1'),
      );
    }
  });
}

class _Name {
  Map<String, String> toJson() => {'first': 'Ada'};
}
