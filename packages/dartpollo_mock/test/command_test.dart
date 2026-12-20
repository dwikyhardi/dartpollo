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
    expect(await run([good, '--host', '0.0.0.0', '--port', '0']), 1);
    expect(lines.last, contains('DARTPOLLO_MOCK_TOKEN'));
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
    final token = write('token', 'secret-password\n');
    final stop = Completer<void>();
    final exit = runCommand(
      const [],
      environment: {
        'DARTPOLLO_MOCK_SCHEMA': schema.path,
        'DARTPOLLO_MOCK_HOST': '0.0.0.0',
        'DARTPOLLO_MOCK_PORT': '0',
        'DARTPOLLO_MOCK_SEED': '5',
        'DARTPOLLO_MOCK_TOKEN_FILE': token.path,
        'DARTPOLLO_MOCK_DEMO': 'true',
        'DARTPOLLO_MOCK_HOSTS': 'mock.example.com, other.example.com',
        'DARTPOLLO_MOCK_ORIGINS': 'https://app.example.com',
        'DARTPOLLO_MOCK_TRUST_PROXY': '1',
      },
      out: lines.add,
      stop: stop.future,
      onStart: (server) {
        final settings = server.api.settings;
        expect(settings.seed, 5);
        expect(settings.server.demo, isTrue);
        expect(settings.server.trustProxy, isTrue);
        expect(settings.server.hosts, [
          'mock.example.com',
          'other.example.com',
        ]);
        expect(settings.server.origins, ['https://app.example.com']);
        stop.complete();
      },
    );
    expect(await exit, 0);
    final report = lines.join('\n');
    expect(report, contains('needs the password'));
    expect(report, isNot(contains('secret-password')));
    expect(report, contains('http://10.0.2.2:'));
    expect(report, contains('  createUser    creates User'));
    expect(report, contains('  likePost        the name does not say'));
    expect(report, contains('Custom scalars without a rule: Grid'));
  });
}
