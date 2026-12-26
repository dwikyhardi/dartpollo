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

  Future<Map<String, Object?>> ask(
    MockServer server,
    String query, [
    Map<String, Object?>? variables,
  ]) async {
    final client = HttpClient();
    final request = await client.postUrl(server.graphQLAddress);
    request
      ..headers.contentType = ContentType.json
      ..write(jsonEncode({'query': query, 'variables': ?variables}));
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
    final schema = write('a.graphql', 'type Query { a: Strin }').path;
    expect(await run([schema]), 1);
    expect(lines.last, contains('Strin'));
    expect(await run([schema, '-s', '${folder.path}/no.yaml']), 1);
    expect(lines.last, startsWith('There is no settings file'));
    final good = write('b.graphql', shopSchema).path;
    final taken = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    expect(await run([good, '--port', '${taken.port}']), 1);
    expect(lines.last, contains('in use by another program'));
    await taken.close();
    // A list of names that allows every name, or an empty one.
    expect(await run([good, '--allow-host', '*']), 1);
    expect(lines.join('\n'), contains('"*" cannot be in "allowedHosts"'));
    expect(
      await run([good], env: {'DARTPOLLO_MOCK_ALLOW_HOSTS': 'shop.test,'}),
      1,
    );
    expect(lines.last, contains('"" cannot be in "allowedHosts"'));
    // Without a person to add one, no schema stops the command.
    expect(await runCommand([], out: lines.add, folder: folder.path), 1);
    expect(lines.last, startsWith('Which schema?'));
  });

  test('a wrong option stops the command before anything starts', () async {
    final good = write('b.graphql', shopSchema).path;
    final free = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = free.port;
    await free.close();
    final missing = '${folder.path}/no.yaml';
    final noSchema = '${folder.path}/no.graphql';
    final cases = <(List<String>, Map<String, String>, String)>[
      (['--port', 'abc'], {}, '"port" must be a whole number'),
      ([], {'DARTPOLLO_MOCK_PORT': 'abc'}, '"port" must be a whole number'),
      (['--port', '70000'], {}, '"port" must be from 0 to 65535'),
      (['--seed', 'abc'], {}, '"seed" must be a whole number'),
      ([], {'DARTPOLLO_MOCK_SEED': 'abc'}, '"seed" must be a whole number'),
      ([], {'DARTPOLLO_MOCK_LAN': 'maybe'}, 'DARTPOLLO_MOCK_LAN must be'),
      ([], {'DARTPOLLO_MOCK_OPEN': 'off'}, 'DARTPOLLO_MOCK_OPEN must be'),
      (['--allow-host', ''], {}, '"" cannot be in "allowedHosts"'),
      ([], {'DARTPOLLO_MOCK_ORIGINS': 'https://a.test/x'}, 'not an origin'),
      (['--settings', missing], {}, 'There is no settings file'),
      ([], {'DARTPOLLO_MOCK_SETTINGS': missing}, 'There is no settings file'),
      ([noSchema], {}, 'Cannot read the schema'),
      ([], {'DARTPOLLO_MOCK_SCHEMA': noSchema}, 'Cannot read the schema'),
    ];
    for (final interactive in [true, false]) {
      for (final (args, env, message) in cases) {
        lines.clear();
        var started = false;
        final stop = Completer<void>();
        final code = await runCommand(
          [
            if (!args.contains('--port') &&
                !env.containsKey('DARTPOLLO_MOCK_PORT')) ...[
              '--port',
              '$port',
            ],
            // The browser case must read the variable.
            if (!env.containsKey('DARTPOLLO_MOCK_OPEN')) '--no-open',
            ...args,
            if (!interactive && !env.containsKey('DARTPOLLO_MOCK_SCHEMA')) good,
          ],
          environment: env,
          out: lines.add,
          stop: stop.future,
          onStart: (_) {
            started = true;
            stop.complete();
          },
          interactive: interactive,
          folder: folder.path,
        ).timeout(const Duration(seconds: 20));
        final what = '$args $env, interactive: $interactive';
        expect(code, 1, reason: what);
        expect(started, isFalse, reason: what);
        expect(lines.join('\n'), isNot(contains('Control page')), reason: what);
        expect(lines.last, contains(message), reason: what);
        // Nothing listens: a server started before the mistake would.
        await (await ServerSocket.bind(
          InternetAddress.loopbackIPv4,
          port,
        )).close();
      }
    }
    // A port in the settings file that cannot work stops it too.
    write('dartpollo_mock.yaml', 'server:\n  port: 70000\n');
    lines.clear();
    final code = await runCommand(
      ['--no-open'],
      environment: const {},
      out: lines.add,
      interactive: true,
      folder: folder.path,
    ).timeout(const Duration(seconds: 20));
    expect(code, 1);
    expect(lines.last, '"port" must be from 0 to 65535, not 70000.');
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
    expect(examples.server.allowedHosts, ['shop.test']);
    MockApi(shopSchema, settings: examples);

    expect(await run(['init', schema, '--settings', settings]), 1);
    expect(lines.last, contains('--force'));

    final nowhere = '${folder.path}/nodir/x.yaml';
    expect(await run(['init', schema, '--settings', nowhere]), 1);
    expect(lines.last, startsWith('Cannot write $nowhere: '));
  });

  test('init shows a record with the key once', () async {
    final schema = write(
      'schema.graphql',
      'type User { id: String! name: String } type Query { user: User }',
    ).path;
    final settings = '${folder.path}/dartpollo_mock.yaml';
    expect(await run(['init', schema, '--settings', settings]), 0);
    expect(
      File(settings).readAsStringSync(),
      contains('#       - {id: my-id, name: "Always this"}\n'),
    );
  });

  /// Starts the command in [folder] and returns the server.
  Future<(MockServer, Future<int>, Completer<void>)> start({
    List<String> args = const ['--port', '0'],
    Map<String, String> env = const {},
    bool interactive = false,
  }) async {
    final stop = Completer<void>();
    addTearDown(() {
      if (!stop.isCompleted) stop.complete();
    });
    final started = Completer<MockServer>();
    final exit = runCommand(
      ['--no-open', ...args],
      environment: env,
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

  test('reloads good files and keeps running with bad ones', () async {
    final schema = write('schema.graphql', 'type Query { name: String! }');
    final settings = write('mock.yaml', '''
schema: schema.graphql
server: {port: 0}
types: {Query: {fields: {name: One}}}
''');
    final (server, exit, stop) = await start(
      args: ['--settings', settings.path],
    );
    expect(await ask(server, '{ name }'), {
      'data': {'name': 'One'},
    });

    write('mock.yaml', settings.readAsStringSync().replaceAll('One', 'Two'));
    await line('Reloaded');
    expect(await ask(server, '{ name }'), {
      'data': {'name': 'Two'},
    });
    expect(lines.join('\n'), isNot(contains('Restart the server')));

    lines.clear();
    write('schema.graphql', 'type Query { name: Strin }');
    await line('the last working version keeps running');
    expect(lines.single, contains('Strin'));
    expect(server.schemaProblem, contains('Strin'));
    expect(await ask(server, '{ name }'), {
      'data': {'name': 'Two'},
    });

    lines.clear();
    schema.writeAsStringSync('type Query { name: String! other: Int! }');
    await line('Reloaded');
    expect((await ask(server, '{ other }'))['data'], isNotNull);
    expect(server.schemaProblem, isNull);

    stop.complete();
    expect(await exit, 0);
  });

  test('the command line comes before the environment and the file', () async {
    write('schema.graphql', shopSchema);
    final settings = write('dartpollo_mock.yaml', '''
schema: schema.graphql
server: {port: 0, lan: true, logVariables: true, allowedHosts: [shop.test]}
''');
    // The environment switches off what the file switches on.
    var (server, _, stop) = await start(
      args: const [],
      env: {'DARTPOLLO_MOCK_LAN': 'false'},
    );
    expect(server.settings.lan, isFalse);
    stop.complete();
    (server, _, stop) = await start(
      args: ['--lan'],
      env: {'DARTPOLLO_MOCK_LAN': 'false'},
    );
    expect(server.settings.lan, isTrue);
    stop.complete();

    // A mistake in the file is found, also when --allow-host replaces it.
    (server, _, stop) = await start(args: ['--allow-host', 'other.test']);
    expect(server.settings.allowedHosts, ['other.test']);
    Future<Object?> variables() async {
      await ask(server, r'query V($id: ID!) { user(id: $id) { id } }', {
        'id': 'User-1',
      });
      return server.link!.requests.last.variables;
    }

    expect(await variables(), isNotNull);
    lines.clear();
    settings.writeAsStringSync(
      settings.readAsStringSync().replaceAll('[shop.test]', '["*"]'),
    );
    await line('the last working version keeps running');
    expect(lines.join('\n'), contains('"*" cannot be in "allowedHosts"'));
    // A reload switches off the variables in the request list.
    lines.clear();
    settings.writeAsStringSync(
      settings
          .readAsStringSync()
          .replaceAll('["*"]', '[shop.test]')
          .replaceAll('logVariables: true', 'logVariables: false'),
    );
    await line('Reloaded');
    expect(await variables(), isNull);
    stop.complete();
  });

  test('init uses DARTPOLLO_MOCK_SETTINGS', () async {
    final schema = write('schema.graphql', shopSchema).path;
    final chosen = '${folder.path}/chosen.yaml';
    // Without the fix, init writes into the current folder.
    final stray = File('dartpollo_mock.yaml');
    final wasThere = stray.existsSync();
    addTearDown(() {
      if (!wasThere && stray.existsSync()) stray.deleteSync();
    });
    expect(
      await run(['init', schema], env: {'DARTPOLLO_MOCK_SETTINGS': chosen}),
      0,
    );
    expect(File(chosen).existsSync(), isTrue);
    expect(lines.last, contains('chosen.yaml'));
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
        'DARTPOLLO_MOCK_ALLOW_HOSTS': 'shop.test, .dev.example.test',
      },
      out: lines.add,
      stop: stop.future,
      onStart: (server) {
        final settings = server.api!.settings;
        expect(settings.seed, 5);
        expect(settings.server.lan, isTrue);
        expect(settings.server.origins, ['https://app.example.com']);
        expect(settings.server.allowedHosts, [
          'shop.test',
          '.dev.example.test',
        ]);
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

  File writeBuildYaml(String schema) => write('build.yaml', '''
targets:
  \$default:
    builders:
      dartpollo_generator|dartpollo:
        options:
          schema_mapping:
            - schema: $schema
              queries_glob: lib/graphql/*.graphql
''');

  test('finds the schema in the folder', () async {
    Directory('${folder.path}/api').createSync();
    write('api/shop.graphql', 'type Query { shop: String! }');
    write('schema.graphql', 'type Query { plain: String! }');
    writeBuildYaml('api/shop.graphql');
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
    // Until the next reload, the saved file is no reason to refuse.
    state = (await control(server, 'GET', 'state')).json;
    if (state['needsSchema'] == true) expect(state['whyCannotSave'], isNull);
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
    expect(state['canSave'], isFalse);
    expect(state['whyCannotSave'], contains('schema.graphql is the schema'));
    // Saving would replace the file of the user, and another kind of file
    // would not be used.
    for (final text in [shopSchema, '{"data": {}}']) {
      final saved = await control(server, 'POST', 'schema', {
        'fileName': 'mine',
        'text': text,
      });
      expect(saved.status, 409);
      expect(saved.message, contains('Fix the mistake'));
    }
    expect(File('${folder.path}/schema.json').existsSync(), isFalse);
    schema.writeAsStringSync('type Query { a: String }');
    await line('Now using the schema');
    expect(await ask(server, '{ a }'), contains('data'));
    stop.complete();
    expect(await exit, 0);
  });

  test('asks for a restart when the first good settings need it', () async {
    write('schema.graphql', shopSchema);
    write('dartpollo_mock.yaml', 'server: {lan: maybe}\n');
    var (server, exit, stop) = await start(interactive: true);
    write('dartpollo_mock.yaml', 'server: {lan: true}\n');
    await line('Restart the server');
    expect(server.settings.lan, isFalse);
    stop.complete();
    expect(await exit, 0);

    // The data file is only read now, so it needs no restart.
    write('dartpollo_mock.yaml', 'server: {lan: maybe}\n');
    lines.clear();
    (server, exit, stop) = await start(interactive: true);
    final data = '${folder.path}/data.json';
    write('dartpollo_mock.yaml', 'server: {stateFile: data.json}\n');
    await line('Now using the schema');
    expect(lines.join('\n'), isNot(contains('Restart the server')));
    server.link!.update('User', 'User-1', {'name': 'Kept'});
    stop.complete();
    expect(await exit, 0);
    expect(File(data).readAsStringSync(), contains('Kept'));
  });

  test(
    'a data file without read permission is left alone',
    () async {
      final data = write('data.json', '{"mine": 1}');
      write('dartpollo_mock.yaml', 'server: {stateFile: data.json}\n');
      Future<void> mode(String mode) => Process.run('chmod', [mode, data.path]);
      await mode('000');
      addTearDown(() => mode('600'));

      // The schema comes later.
      final (server, exit, stop) = await start(interactive: true);
      final schema = write('schema.graphql', shopSchema);
      await line('Cannot read ${data.path}');
      final state = (await control(server, 'GET', 'state')).json;
      expect(state['needsSchema'], isTrue);
      expect(state['schemaProblem'], contains(data.path));
      // Another try gives the same answer.
      schema.writeAsStringSync('$shopSchema\n# changed');
      await Future<void>.delayed(const Duration(seconds: 2));
      expect(server.api, isNull);
      stop.complete();
      expect(await exit, 0);

      // The schema is there at the start.
      lines.clear();
      expect(
        await runCommand(
          ['--port', '0'],
          environment: const {},
          out: lines.add,
          folder: folder.path,
        ).timeout(const Duration(seconds: 20)),
        1,
      );
      expect(lines.single, contains('Cannot read ${data.path}'));
      await mode('600');
      expect(data.readAsStringSync(), '{"mine": 1}');
    },
    skip: Platform.isWindows ? 'Windows has no chmod.' : false,
  );

  test('offers to add a schema only where the server uses it', () async {
    writeBuildYaml('github.schema.graphql');
    var asked = 0;
    final remote = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(remote.close);
    remote.listen((request) async {
      asked++;
      await request.drain<void>();
      await request.response.close();
    });
    final (server, exit, stop) = await start(interactive: true);
    final wanted = File('${folder.path}/github.schema.graphql').absolute.path;
    var state = (await control(server, 'GET', 'state')).json;
    expect(state['needsSchema'], isTrue);
    expect(state['schema'], isEmpty);
    expect(state['canSave'], isFalse);
    expect(state['whyCannotSave'], contains(wanted));
    // The terminal and GraphQL say the same, not "put schema.graphql in".
    expect(lines.join('\n'), contains('Schema            The schema must be'));
    expect(
      ((await ask(server, '{ __typename }'))['errors']! as List).single,
      {'message': contains(wanted)},
    );
    // The download would send the key and then be thrown away.
    final fetched = await control(server, 'POST', 'schema/fetch', {
      'address': 'http://127.0.0.1:${remote.port}/graphql',
      'authorization': 'Bearer abc',
    });
    expect(fetched.status, 409);
    expect(fetched.message, contains(wanted));
    expect(asked, 0);
    final saved = await control(server, 'POST', 'schema', {
      'fileName': 'mine.graphql',
      'text': shopSchema,
    });
    expect(saved.status, 409);
    expect(folder.listSync(), hasLength(1), reason: 'only build.yaml');
    // A broken file that build.yaml names needs a fix, not another file.
    write('github.schema.graphql', 'type Query { a: Strin }');
    final watch = Stopwatch()..start();
    while (!'${state['schemaProblem']}'.contains('Strin') &&
        watch.elapsed.inSeconds < 20) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      state = (await control(server, 'GET', 'state')).json;
    }
    expect(state['canSave'], isFalse);
    expect(state['whyCannotSave'], contains('Fix the mistake'));
    File('${folder.path}/github.schema.graphql').deleteSync();

    File('${folder.path}/build.yaml').deleteSync();
    watch.reset();
    while (state['canSave'] != true && watch.elapsed.inSeconds < 20) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      state = (await control(server, 'GET', 'state')).json;
    }
    expect(state['canSave'], isTrue);
    expect(state['whyCannotSave'], isNull);
    stop.complete();
    expect(await exit, 0);
  });

  test(
    'saves the schema only as a new file',
    () async {
      final outside = Directory.systemTemp.createTempSync('outside');
      addTearDown(() => outside.deleteSync(recursive: true));
      final target = File('${outside.path}/target.graphql');
      // A link that points out of the folder, to a file that is not there.
      Link('${folder.path}/schema.graphql').createSync(target.path);
      final (server, exit, stop) = await start(interactive: true);
      final state = (await control(server, 'GET', 'state')).json;
      expect(state['canSave'], isFalse);
      expect(state['whyCannotSave'], contains('is a link'));
      final saved = await control(server, 'POST', 'schema', {
        'fileName': 'mine.graphql',
        'text': shopSchema,
      });
      expect(saved.status, 409, reason: '${saved.json}');
      expect(saved.message, contains('is a link'));
      expect(target.existsSync(), isFalse);
      stop.complete();
      expect(await exit, 0);
    },
    skip: Platform.isWindows ? 'Links need extra rights on Windows.' : false,
  );

  for (final link in [false, true]) {
    test(
      'a ${link ? 'link to a folder' : 'folder'} named like a schema file is '
      'no place to save',
      () async {
        final name = '${folder.path}/schema.graphql';
        if (link) {
          final target = Directory('${folder.path}/real')..createSync();
          Link(name).createSync(target.path);
        } else {
          Directory(name).createSync();
        }
        final (server, exit, stop) = await start(interactive: true);
        final state = (await control(server, 'GET', 'state')).json;
        expect(state['canSave'], isFalse);
        expect(state['whyCannotSave'], contains('is not a schema file'));
        stop.complete();
        expect(await exit, 0);
      },
      skip: link && Platform.isWindows
          ? 'Links need extra rights on Windows.'
          : false,
    );
  }

  test(
    'a browser that does not answer does not stop the server',
    () async {
      final bin = Directory('${folder.path}/bin')..createSync();
      final marker = File('${folder.path}/opened');
      for (final name in ['open', 'xdg-open']) {
        File('${bin.path}/$name').writeAsStringSync(
          '#!/bin/sh\necho \$\$ > "${marker.path}"\nexec sleep 60\n',
        );
      }
      await Process.run('chmod', [
        '+x',
        '${bin.path}/open',
        '${bin.path}/xdg-open',
      ]);
      final stop = Completer<void>();
      final started = Completer<MockServer>();
      final exit = runCommand(
        // --open comes before the environment.
        ['--port', '0', '--open'],
        environment: {
          'PATH': '${bin.path}:${Platform.environment['PATH']}',
          'DARTPOLLO_MOCK_OPEN': 'false',
        },
        out: lines.add,
        stop: stop.future,
        onStart: started.complete,
        interactive: true,
        folder: folder.path,
      );
      await started.future.timeout(const Duration(seconds: 20));
      final watch = Stopwatch()..start();
      while (!marker.existsSync() || marker.readAsStringSync().trim().isEmpty) {
        if (watch.elapsed.inSeconds > 20) fail('The browser was not opened.');
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      final opener = int.parse(marker.readAsStringSync().trim());
      addTearDown(() => Process.killPid(opener));
      write('schema.graphql', shopSchema);
      await line('Now using the schema');
      stop.complete();
      expect(await exit.timeout(const Duration(seconds: 10)), 0);
    },
    skip: Platform.isWindows ? 'The fake browser is a shell script.' : false,
  );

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
    // A key that was copied with an ellipsis or curly quotes.
    final key = await control(server, 'POST', 'schema/fetch', {
      'address': '${remote.graphQLAddress}',
      'authorization': 'Bearer s3cret\u2026',
    });
    expect(key.status, 400);
    expect(key.message, contains('"authorization"'));
    expect('${key.json}$lines', isNot(contains('s3cret')));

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
