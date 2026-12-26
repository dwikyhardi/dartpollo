import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

const String good =
    '{"data": {"__schema": {"queryType": {"name": "Query"}, "types": '
    '[{"kind": "OBJECT", "name": "Query", "fields": [{"name": "a", "args": [], '
    '"type": {"kind": "SCALAR", "name": "Int"}}]}], "directives": '
    '[{"name": "tag", "args": [], "locations": ["FIELD"], '
    '"isRepeatable": true}]}}}';

/// `tool/fetch_schema.dart` against a server on this computer.
void main() {
  late Directory folder;
  late File output;
  late HttpServer server;
  late String address;
  late (int, String) Function(String query) answer;
  final queries = <String>[];

  setUp(() async {
    folder = Directory.systemTemp.createTempSync('fetch_schema_');
    output = File('${folder.path}/schema')..writeAsStringSync('good schema');
    queries.clear();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    address = 'http://127.0.0.1:${server.port}/graphql';
    server.listen((request) async {
      final body = jsonDecode(await utf8.decodeStream(request)) as Map;
      queries.add(body['query'] as String);
      final (status, text) = answer(queries.last);
      request.response
        ..statusCode = status
        ..headers.contentType = ContentType.json
        ..write(text);
      await request.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    folder.deleteSync(recursive: true);
  });

  Future<ProcessResult> fetch(List<String> arguments) => Process.run(
    Platform.resolvedExecutable,
    ['run', 'tool/fetch_schema.dart', ...arguments],
    workingDirectory: '../..',
  );

  Future<ProcessResult> fetchHere([List<String> more = const []]) => fetch([
    '-e',
    address,
    '-o',
    output.path,
    ...more,
  ]);

  for (final arguments in [
    ['--help'],
    <String>[],
  ]) {
    test('prints its options for $arguments', () async {
      final result = await fetch(arguments);
      expect(result.stdout, contains('--endpoint'));
      expect(result.stderr, isEmpty);
      expect(result.exitCode, 0);
    });
  }

  test('names a missing option before it sends anything', () async {
    answer = (_) => (200, good);
    for (final (arguments, message) in [
      (['-o', output.path], '--endpoint is missing'),
      (['-e', address, '--json'], '--output is missing'),
      (['-e', 'localhost/graphql', '-o', output.path], 'not a web address'),
      (['--wrong'], 'wrong'),
    ]) {
      final result = await fetch(arguments);
      expect(result.stderr, contains(message));
      expect(result.stderr, contains('--authorization'));
      expect(result.stderr, isNot(contains('.dart')));
      expect(result.exitCode, 64);
    }
    expect(queries, isEmpty);
    expect(output.readAsStringSync(), 'good schema');
  });

  test('writes the schema, or the JSON of the server', () async {
    answer = (_) => (200, good);
    expect((await fetchHere()).exitCode, 0);
    expect(
      output.readAsStringSync(),
      'directive @tag repeatable on FIELD\n\ntype Query {\n  a: Int\n}\n',
    );
    expect(queries, [contains('isRepeatable')]);

    expect((await fetchHere(['--json'])).exitCode, 0);
    expect(output.readAsStringSync(), good);
  });

  test('keeps the file when the answer is no schema', () async {
    for (final (status, text) in [
      (401, '{"message": "Bad credentials"}'),
      (500, '<h1>Broken</h1>'),
      (200, '{"errors": [{"message": "No introspection"}], "data": null}'),
      (200, '{"data": {"__schema": {}}}'),
      (200, '[]'),
    ]) {
      answer = (_) => (status, text);
      for (final more in [
        <String>[],
        ['--json'],
      ]) {
        final result = await fetchHere(more);
        expect(result.exitCode, 1);
        expect(result.stderr, contains('status $status'));
        expect(result.stderr, contains(text));
        expect(result.stderr, isNot(contains('.dart')));
        expect(output.readAsStringSync(), 'good schema');
      }
    }
  });

  test('does not print a key', () async {
    answer = (_) => (
      401,
      r'{"message": "Bearer s3cret and k3y: no s3cret, \"d1gest\", '
          r'ab\/cd\u002Bef gh\\u0041ij gh\u0041ij"}',
    );
    final refused = await fetchHere([
      '-a',
      'Bearer s3cret',
      '-H',
      'X-Key: k3y',
      '-H',
      'X-Digest: a="d1gest"',
      '-H',
      'X-Path: ab/cd+ef',
      '-H',
      r'X-Raw: gh\u0041ij',
    ]);
    expect(refused.stderr, contains('status 401'));
    // A key with a line break cannot be sent.
    final unsent = await fetchHere(['-a', 'Bearer s3cret\nx']);
    for (final result in [refused, unsent]) {
      expect(result.exitCode, 1);
      expect(result.stderr, isNotEmpty);
      expect('${result.stdout}${result.stderr}', isNot(contains('s3cret')));
      expect('${result.stdout}${result.stderr}', isNot(contains('k3y')));
      expect('${result.stdout}${result.stderr}', isNot(contains('d1gest')));
      expect('${result.stdout}${result.stderr}', isNot(contains('ef')));
      expect('${result.stdout}${result.stderr}', isNot(contains('ij')));
    }
  });

  test('says that the server cannot be reached', () async {
    await server.close(force: true);
    final result = await fetchHere();
    expect(result.exitCode, 1);
    expect(result.stderr, contains('Connection refused'));
    expect(result.stderr, isNot(contains('.dart')));
  });

  test('asks an older server without isRepeatable', () async {
    answer = (query) => query.contains('isRepeatable')
        ? (400, '{"errors": [{"message": "Validation failed"}]}')
        : (200, good.replaceFirst(', "isRepeatable": true', ''));
    final result = await fetchHere();
    expect(result.stderr, isEmpty);
    expect(result.exitCode, 0);
    expect(output.readAsStringSync(), contains('directive @tag on FIELD'));
    expect(queries, hasLength(2));
  });
}
