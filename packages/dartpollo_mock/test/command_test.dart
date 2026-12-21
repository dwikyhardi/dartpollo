@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dartpollo_mock/server.dart';
import 'package:dartpollo_mock/src/version.dart';
import 'package:test/test.dart';

import '../tool/embed_page.dart';
import 'schema.dart';

void main() {
  late Directory folder;
  late List<String> lines;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('mock');
    lines = [];
  });
  tearDown(() => folder.deleteSync(recursive: true));

  File write(String name, String text) =>
      File('${folder.path}/$name')..writeAsStringSync(text);

  Future<int> run(List<String> args, {Map<String, String> env = const {}}) =>
      runCommand(args, environment: env, out: lines.add);

  Future<Map<String, Object?>> ask(MockServer server, String query) async {
    final client = HttpClient();
    final request = await client.postUrl(server.graphQLAddress);
    request
      ..headers.contentType = ContentType.json
      ..write(jsonEncode({'query': query}));
    final text = await utf8.decodeStream(await request.close());
    client.close();
    return jsonDecode(text) as Map<String, Object?>;
  }

  /// Waits for a line, without a fixed time.
  Future<void> line(String part) async {
    final watch = Stopwatch()..start();
    while (!lines.any((line) => line.contains(part))) {
      if (watch.elapsed > const Duration(seconds: 20)) {
        fail('No "$part" in:\n${lines.join('\n')}');
      }
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }

  test('the page and version are up to date', () {
    expect(
      File('lib/src/server/page.g.dart').readAsStringSync(),
      embed(),
      reason: 'Run "dart tool/embed_page.dart".',
    );
    expect(
      File('pubspec.yaml').readAsStringSync(),
      contains('\nversion: $packageVersion\n'),
    );
  });

  test('explains wrong use', () async {
    expect(await run(['--help']), 0);
    expect(lines.single, contains('dartpollo_mock init <schema>'));
    expect(await run(['--nope']), 64);
    expect(await run(['missing.graphql']), 1);
    expect(lines.last, startsWith('Cannot read the schema missing.graphql'));
    final schema = write('a.graphql', 'type Query { a: Strin }').path;
    expect(await run([schema]), 1);
    expect(lines.last, contains('Strin'));
    expect(await run([schema, '--port', 'x']), 1);
    expect(lines.last, '"port" must be a whole number, not "x".');
    expect(await run([schema, '-s', '${folder.path}/no.yaml']), 1);
    expect(lines.last, startsWith('There is no settings file'));
    final good = write('b.graphql', shopSchema).path;
    final taken = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    expect(await run([good, '--port', '${taken.port}']), 1);
    expect(lines.last, contains('in use by another program'));
    await taken.close();
    expect(await run([good], env: {'DARTPOLLO_MOCK_LAN': 'maybe'}), 1);
    expect(lines.last, contains('must be true or false'));
    // Without a person to add one, no schema stops the command.
    expect(await runCommand([], out: lines.add, folder: folder.path), 1);
    expect(lines.last, startsWith('Which schema?'));
  });

  test('init writes settings that work', () async {
    final schema = write('schema.graphql', shopSchema).path;
    final settings = '${folder.path}/dartpollo_mock.yaml';
    expect(await run(['init', schema, '--settings', settings]), 0);
    final text = File(settings).readAsStringSync();
    expect(text, contains('\nschema: schema.graphql\n'));
    expect(text, contains(r'  Grid: {$pattern: "????-####"}'));
    expect(text, contains('#   likePost: {action: update, type: Post}'));
    final api = MockApi(shopSchema, settings: MockSettings.fromYaml(text));
    expect(api.scalarsWithoutRule, isEmpty);
    // The examples in comments work too.
    final all = text.replaceAllMapped(
      RegExp(r'^# ?(\w+:$|  .*|\w+: \S.*)$', multiLine: true),
      (m) => m[1]!,
    );
    final examples = MockSettings.fromYaml(all);
    expect(examples.failures, hasLength(4));
    expect(examples.mutations, contains('likePost'));
    expect(examples.server.origins, contains('https://app.example.com'));
    MockApi(shopSchema, settings: examples);

    expect(await run(['init', schema, '--settings', settings]), 1);
    expect(lines.last, contains('--force'));
  });

  test('reloads good files and keeps running with bad ones', () async {
    final schema = write('schema.graphql', 'type Query { name: String! }');
    final settings = write('mock.yaml', '''
schema: schema.graphql
server: {port: 0}
types: {Query: {fields: {name: One}}}
''');
    final stop = Completer<void>();
    final started = Completer<MockServer>();
    final exit = runCommand(
      ['--settings', settings.path],
      environment: {},
      out: lines.add,
      stop: stop.future,
      onStart: started.complete,
    );
    final server = await started.future;
    expect(await ask(server, '{ name }'), {
      'data': {'name': 'One'},
    });

    write('mock.yaml', settings.readAsStringSync().replaceAll('One', 'Two'));
    await line('Reloaded');
    expect(await ask(server, '{ name }'), {
      'data': {'name': 'Two'},
    });

    lines.clear();
    write('schema.graphql', 'type Query { name: Strin }');
    await line('the last working version keeps running');
    expect(lines.single, contains('Strin'));
    expect(await ask(server, '{ name }'), {
      'data': {'name': 'Two'},
    });

    lines.clear();
    schema.writeAsStringSync('type Query { name: String! other: Int! }');
    await line('Reloaded');
    expect((await ask(server, '{ other }'))['data'], isNotNull);

    stop.complete();
    expect(await exit, 0);
  });

  test('environment variables and the startup report work', () async {
    final schema = write('schema.graphql', shopSchema);
    final stop = Completer<void>();
    final exit = runCommand(
      const [],
      environment: {
        'DARTPOLLO_MOCK_SCHEMA': schema.path,
        'DARTPOLLO_MOCK_PORT': '0',
        'DARTPOLLO_MOCK_SEED': '5',
        'DARTPOLLO_MOCK_LAN': 'true',
        'DARTPOLLO_MOCK_ORIGINS': 'https://app.example.com',
      },
      out: lines.add,
      stop: stop.future,
      onStart: (server) {
        final settings = server.api!.settings;
        expect(settings.seed, 5);
        expect(settings.server.lan, isTrue);
        expect(settings.server.origins, ['https://app.example.com']);
        stop.complete();
      },
    );
    expect(await exit, 0);
    final report = lines.join('\n');
    expect(
      report,
      contains(
        'Anyone on this network can reach it. Never put it on the internet.',
      ),
    );
    expect(report, contains('http://10.0.2.2:'));
    expect(report, contains('  createUser    creates User'));
    expect(report, contains('  likePost        the name does not say'));
    expect(report, contains('Custom scalars without a rule: Grid'));
  });

  /// Starts the command in [folder] and returns the server.
  Future<(MockServer, Future<int>, Completer<void>)> start({
    List<String> args = const ['--port', '0'],
    bool interactive = false,
  }) async {
    final stop = Completer<void>();
    final started = Completer<MockServer>();
    final exit = runCommand(
      ['--no-open', ...args],
      environment: const {},
      out: lines.add,
      stop: stop.future,
      onStart: started.complete,
      interactive: interactive,
      folder: folder.path,
    );
    return (
      await started.future.timeout(const Duration(seconds: 20)),
      exit,
      stop,
    );
  }

  test('finds the schema in the folder', () async {
    Directory('${folder.path}/api').createSync();
    write('api/shop.graphql', 'type Query { shop: String! }');
    write('schema.graphql', 'type Query { plain: String! }');
    write('build.yaml', '''
targets:
  \$default:
    builders:
      dartpollo_generator|dartpollo:
        options:
          schema_mapping:
            - schema: api/shop.graphql
              queries_glob: lib/graphql/*.graphql
''');
    Future<String> found() async {
      final (server, exit, stop) = await start();
      final schema = server.settings.schema.single;
      stop.complete();
      expect(await exit, 0);
      return schema;
    }

    // The schema of the dartpollo project comes before schema.graphql.
    expect(await found(), endsWith('api${Platform.pathSeparator}shop.graphql'));
    File('${folder.path}/build.yaml').deleteSync();
    expect(await found(), endsWith('schema.graphql'));
    write('dartpollo_mock.yaml', 'schema: api/shop.graphql\n');
    expect(await found(), endsWith('shop.graphql'));
  });

  Future<Reply> control(
    MockServer server,
    String method,
    String path, [
    Map<String, Object?>? body,
  ]) async {
    final client = HttpClient();
    final request = await client.openUrl(
      method,
      server.address.replace(path: '/control/api/$path'),
    );
    if (body != null) {
      request
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(body));
    }
    final response = await request.close();
    final text = await utf8.decodeStream(response);
    client.close();
    return (status: response.statusCode, json: jsonDecode(text) as Json);
  }

  test('waits for a schema and uses the one from the control page', () async {
    final (server, exit, stop) = await start(interactive: true);
    expect(lines.join('\n'), contains('none yet'));
    var state = (await control(server, 'GET', 'state')).json;
    expect(state['needsSchema'], isTrue);
    expect(state['folder'], folder.absolute.path);
    expect(state['address'], '${server.graphQLAddress}');
    final waiting = await ask(server, '{ __typename }');
    expect(
      (waiting['errors']! as List).single,
      {
        'message':
            'There is no schema yet. Open ${server.controlAddress} to '
            'add one.',
      },
    );

    final broken = await control(server, 'POST', 'schema', {
      'fileName': 'mine.graphql',
      'text': 'type Query { a: Strin }',
    });
    expect(broken.status, 400);
    expect(broken.message, contains('Strin'));
    expect(broken.message, contains('pick another one'));
    expect(File('${folder.path}/schema.graphql').existsSync(), isFalse);

    final saved = await control(server, 'POST', 'schema', {
      'fileName': 'mine.graphql',
      'text': shopSchema,
    });
    expect(saved.status, 200);
    expect(
      saved.json['saved'],
      '${folder.absolute.path}${Platform.pathSeparator}schema.graphql',
    );
    await line('Now using the schema');
    state = (await control(server, 'GET', 'state')).json;
    expect(state['needsSchema'], isFalse);
    expect(await ask(server, '{ viewer { id } }'), {
      'data': {
        'viewer': {'id': 'User-1'},
      },
    });
    final again = await control(server, 'POST', 'schema', {
      'fileName': 'mine.graphql',
      'text': shopSchema,
    });
    expect(again.status, 409);
    stop.complete();
    expect(await exit, 0);
  });

  test('a broken schema in the folder is shown until it is fixed', () async {
    final schema = write('schema.graphql', 'type Query { a: Strin }');
    final (server, exit, stop) = await start(interactive: true);
    final state = (await control(server, 'GET', 'state')).json;
    expect(state['needsSchema'], isTrue);
    expect(state['schemaProblem'], contains('Strin'));
    // Saving would replace the file of the user.
    final saved = await control(server, 'POST', 'schema', {
      'fileName': 'mine.graphql',
      'text': shopSchema,
    });
    expect(saved.status, 409);
    expect(saved.message, contains('already exists'));
    schema.writeAsStringSync('type Query { a: String }');
    await line('Now using the schema');
    expect(await ask(server, '{ a }'), contains('data'));
    stop.complete();
    expect(await exit, 0);
  });

  test('gets a schema from a running server', () async {
    final remote = await MockServer.start(
      MockApi(
        shopSchema,
        settings: const MockSettings(server: MockServerSettings(port: 0)),
      ),
    );
    addTearDown(remote.close);
    final (server, exit, stop) = await start(interactive: true);
    final nothing = await control(server, 'POST', 'schema/fetch', {
      'address': 'http://127.0.0.1:${remote.port}/nothing',
    });
    expect(nothing.status, 502);
    expect(nothing.message, contains('ask the team for the schema file'));
    final wrong = await control(server, 'POST', 'schema/fetch', {
      'address': 'not an address',
    });
    expect(wrong.status, 400);

    final saved = await control(server, 'POST', 'schema/fetch', {
      'address': '${remote.graphQLAddress}',
      'authorization': 'Bearer abc',
    });
    expect(saved.status, 200, reason: '${saved.json}');
    expect(saved.json['saved'], endsWith('schema.json'));
    await line('Now using the schema');
    expect(await ask(server, '{ viewer { id } }'), {
      'data': {
        'viewer': {'id': 'User-1'},
      },
    });
    stop.complete();
    expect(await exit, 0);
  });
}

typedef Reply = ({int status, Json json});
typedef Json = Map<String, Object?>;

extension on Reply {
  String get message =>
      ((this.json['errors']! as List).first as Json)['message']! as String;
}
