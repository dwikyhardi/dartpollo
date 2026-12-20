@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:dartpollo/dartpollo.dart';
import 'package:dartpollo_mock/server.dart';
import 'package:dartpollo_mock/src/server/multipart.dart';
import 'package:dio/dio.dart' show DioMediaType, MultipartFile;
import 'package:gql/language.dart';
import 'package:gql_link/gql_link.dart';
import 'package:json_annotation/json_annotation.dart';
import 'package:test/test.dart';

import 'ask.dart';

const schema = '''
scalar Upload

type Photo { id: ID! title: String filename: String mimeType: String! size: Int! url: String! }
type Stored { filename: String! mimetype: String! url: String! }
type Attachment { caption: String filename: String! size: Int! url: String! }
type Message { id: ID! text: String! cover: Attachment attachments: [Attachment!]! }
type User { id: ID! name: String! avatarUrl: String! }
type SavePayload { success: Boolean! document: Stored }

type Query { photos: [Photo!]! photo(id: ID!): Photo message(id: ID!): Message user(id: ID!): User }

input AttachmentInput { file: Upload! caption: String }
input MessageInput { text: String! cover: Upload attachments: [AttachmentInput!] }

type Mutation {
  uploadPhoto(file: Upload!, title: String, filename: String): Photo!
  updatePhoto(id: ID!, file: Upload): Photo!
  uploadPhotos(files: [Upload!]!): [Photo!]!
  createMessage(input: MessageInput!): Message!
  uploadAvatar(userId: ID!, avatar: Upload!): User!
  singleUpload(file: Upload!): Stored!
  multipleUpload(files: [Upload!]!): [Stored!]!
  saveFile(file: Upload!): SavePayload!
  say(text: String!): Boolean!
}
''';

/// Any operation, as `dartpollo_generator` writes them.
class Operation extends GraphQLQuery<Json, JsonSerializable> {
  Operation(String text, this._variables) {
    document = parseString(text);
  }

  final Json _variables;

  @override
  Json getVariablesMap() => _variables;

  @override
  Json parse(Json json) => json;

  @override
  List<Object?> get props => [document, _variables];
}

MultipartFile png(String name, [int size = 3]) => MultipartFile.fromBytes(
  List.filled(size, 7),
  filename: name,
  contentType: DioMediaType('image', 'png'),
);

void main() {
  final api = MockApi(
    schema,
    settings: const MockSettings(server: MockServerSettings(port: 0)),
  );

  test('the plans know which mutations use a file', () {
    expect(
      {
        for (final MapEntry(:key, :value) in api.mutationPlans.entries)
          key: value.description,
      },
      {
        'uploadPhoto': 'creates Photo',
        'updatePhoto': 'updates Photo',
        'uploadPhotos':
            'it changes several objects at once, which is not supported',
        'createMessage': 'creates Message',
        'uploadAvatar': 'the type that "avatar" belongs to is not clear',
        'singleUpload':
            'the name does not say whether it creates, updates or deletes',
        'multipleUpload':
            'the name does not say whether it creates, updates or deletes',
        'saveFile': 'the type that "file" belongs to is not clear',
        'say': 'the name does not say whether it creates, updates or deletes',
      },
    );
  });

  // Each step runs in the test link and over HTTP. Both must answer the same.
  group('a client sends', () {
    late MockServer server;
    late DartpolloClient overHttp;
    late MockLink link;
    late DartpolloClient inTest;

    setUp(() async {
      server = await MockServer.start(api);
      overHttp = DartpolloClient('${server.graphQLAddress}');
      link = api.link();
      inTest = DartpolloClient.fromLink(link);
    });
    tearDown(() async {
      overHttp.dispose();
      await server.close();
    });

    // A file can be sent once, so each client gets its own.
    Future<Json> both(String text, [Json Function()? variables]) async {
      final answers = [
        for (final client in [overHttp, inTest])
          await client.execute(Operation(text, variables?.call() ?? {})),
      ];
      for (final answer in answers) {
        expect(answer.errors, isNull);
      }
      expect(answers.first.data, answers.last.data);
      return answers.first.data!;
    }

    test('a file that becomes an object', () async {
      const fields = '{ id title filename mimeType size url }';
      final created = await both(
        'mutation(\$file: Upload!) { uploadPhoto(file: \$file, title: "Me") $fields }',
        () => {'file': png('résumé "1" 📄.png', 300000)},
      );
      final photo = created['uploadPhoto']! as Json;
      expect(photo, {
        'id': 'Photo-11',
        'title': 'Me',
        'filename': 'résumé "1" 📄.png',
        'mimeType': 'image/png',
        'size': 300000,
        'url': startsWith('https://example.com/'),
      });
      // It is remembered, and another file replaces what is known about it.
      expect(
        ((await both('{ photos $fields }'))['photos']! as List).first,
        photo,
      );
      final changed = await both(
        'mutation(\$file: Upload) { updatePhoto(id: "Photo-11", file: \$file) $fields }',
        () => {
          'file': MultipartFile.fromString('hi', filename: 'a.txt'),
        },
      );
      expect(changed['updatePhoto'], {
        ...photo,
        'filename': 'a.txt',
        'mimeType': 'text/plain',
        'size': 2,
      });
    });

    test('a file with a name of its own', () async {
      const text = r'''
        mutation($file: Upload!, $name: String) {
          uploadPhoto(file: $file, filename: $name) { filename size }
        }''';
      expect(
        await both(text, () => {'file': png('a.png'), 'name': 'b.png'}),
        {
          'uploadPhoto': {'filename': 'b.png', 'size': 3},
        },
      );
      final unnamed = await both(
        'mutation(\$file: Upload!) { singleUpload(file: \$file) { filename mimetype } }',
        () => {
          'file': MultipartFile.fromBytes([1]),
        },
      );
      expect(unnamed['singleUpload'], {
        'filename': endsWith('.txt'),
        'mimetype': 'application/octet-stream',
      });
    });

    test('files inside other inputs', () async {
      final created = await both(
        r'''
        mutation($input: MessageInput!) {
          createMessage(input: $input) {
            id text cover { filename size caption } attachments { filename size caption url }
          }
        }''',
        () => {
          'input': {
            'text': 'Hello',
            'cover': png('cover.png', 5),
            'attachments': [
              {'file': png('a.png', 1), 'caption': 'A'},
              {'file': png('b.png', 2)},
            ],
          },
        },
      );
      expect(created['createMessage'], {
        'id': 'Message-11',
        'text': 'Hello',
        'cover': {
          'filename': 'cover.png',
          'size': 5,
          'caption': anyOf(isNull, isA<String>()),
        },
        'attachments': [
          {
            'filename': 'a.png',
            'size': 1,
            'caption': 'A',
            'url': startsWith('https://'),
          },
          {
            'filename': 'b.png',
            'size': 2,
            'caption': anyOf(isNull, isA<String>()),
            'url': startsWith('https://'),
          },
        ],
      });
    });

    test('files to mutations that change nothing', () async {
      final data = await both(
        r'''
        mutation($a: Upload!, $many: [Upload!]!) {
          singleUpload(file: $a) { filename mimetype }
          multipleUpload(files: $many) { filename url }
          saveFile(file: $a) { success document { filename } }
          uploadPhotos(files: $many) { filename size }
          uploadAvatar(userId: "User-3", avatar: $a) { id avatarUrl }
        }''',
        () => {
          'a': png('a.png'),
          'many': [png('x.png', 1), png('y.png', 2)],
        },
      );
      expect(data['singleUpload'], {
        'filename': 'a.png',
        'mimetype': 'image/png',
      });
      expect(
        [
          for (final file in data['multipleUpload']! as List)
            (file as Json)['filename'],
        ],
        ['x.png', 'y.png'],
      );
      expect((data['saveFile']! as Json)['document'], {'filename': 'a.png'});
      expect(data['uploadPhotos'], [
        {'filename': 'x.png', 'size': 1},
        {'filename': 'y.png', 'size': 2},
      ]);
      expect(data['uploadAvatar'], {
        'id': 'User-3',
        'avatarUrl': contains('user-3.png'),
      });
      expect(
        await both(
          r'mutation($f: [Upload!]!) { multipleUpload(files: $f) { url } }',
          () => {'f': <Object>[]},
        ),
        {'multipleUpload': <Object>[]},
      );
    });

    test('something else than a file', () async {
      for (final client in [overHttp, inTest]) {
        final answer = await client.execute(
          Operation(
            r'mutation($f: Upload!) { singleUpload(file: $f) { url } }',
            const {'f': 'a.png'},
          ),
        );
        expect(answer.errors!.single.message, contains('not a file: "a.png"'));
        final swapped = await client.execute(
          Operation(
            r'mutation($t: String!) { say(text: $t) }',
            {'t': png('a.png')},
          ),
        );
        expect(
          swapped.errors!.single.message,
          contains('a non string value: file a.png'),
        );
      }
      expect(
        await link.errors('mutation { singleUpload(file: "a") { url } }'),
        [contains('Use a variable')],
      );
    });

    test('a file that tests can check', () async {
      await inTest.execute(
        Operation(
          r'mutation($f: Upload!) { singleUpload(file: $f) { url } }',
          {'f': png('a.png', 9)},
        ),
      );
      final file = link.requests.single.variables!['f']! as MockFile;
      expect((file.name, file.type, file.size), ('a.png', 'image/png', 9));
      expect(
        () => inTest.execute(
          Operation('{ photos { id } }', const {'x': Object()}),
        ),
        throwsA(isA<RequestFormatException>()),
      );
    });
  });

  group('the server', () {
    late HttpClient client;
    final running = <MockServer>[];
    setUp(() => client = HttpClient());
    tearDown(() async {
      client.close(force: true);
      for (final server in running) {
        await server.close();
      }
      running.clear();
    });

    Future<MockServer> start({
      List<String> origins = const ['*'],
      MockLimits limits = const MockLimits(),
    }) async {
      final server = await MockServer.start(
        MockApi(
          schema,
          settings: MockSettings(
            limits: limits,
            server: MockServerSettings(port: 0, origins: origins),
          ),
        ),
      );
      running.add(server);
      return server;
    }

    const operations =
        r'{"query": "mutation($f: Upload!) { singleUpload(file: $f) { filename } }", "variables": {"f": null}}';
    const places = '{"0": ["variables.f"]}';
    String field(String name, String value) =>
        '--x\r\nContent-Disposition: form-data; name="$name"\r\n\r\n$value\r\n';
    String file(String name, [String content = 'abc']) =>
        '--x\r\nContent-Disposition: form-data; name="$name"; filename="a.txt"\r\n'
        'Content-Type: text/plain\r\n\r\n$content\r\n';

    Future<(int, String)> send(
      MockServer server,
      String body, {
      String type = 'multipart/form-data; boundary=x',
      Map<String, String> headers = const {},
    }) async {
      final request = await client.postUrl(server.graphQLAddress);
      request.headers.set('content-type', type);
      headers.forEach(request.headers.set);
      request.write(body);
      final response = await request.close();
      return (response.statusCode, await utf8.decodeStream(response));
    }

    final good =
        '${field('operations', operations)}${field('map', places)}${file('0')}--x--\r\n';

    test('explains forms it cannot read, and goes on', () async {
      final server = await start();
      Future<void> refuses(String body, String message, {String? type}) async {
        final (status, text) = await send(
          server,
          body,
          type: type ?? 'multipart/form-data; boundary=x',
        );
        expect(text, contains(message));
        expect(status, 400);
      }

      final begin = field('operations', operations);
      await refuses(good, 'boundary', type: 'multipart/form-data');
      await refuses('nothing', 'ends too early');
      await refuses('--x--\r\n', 'starts with the fields');
      await refuses('${file('0')}--x--', 'starts with the fields');
      await refuses('$begin${file('0')}--x--', 'starts with the fields');
      await refuses('$begin${field('map', '[]')}--x--', 'must look like');
      await refuses(
        '$begin${field('map', '{"0": "variables.f"}')}--x--',
        'must look like',
      );
      await refuses('$begin${field('map', places)}--x--', 'was not sent');
      await refuses(
        '$begin${field('map', places)}${file('0').substring(0, 90)}',
        'ends too early',
      );
      for (final path in ['variables.g', 'variables.f.0', 'query', '', '0']) {
        await refuses(
          '$begin${field('map', '{"0": ["$path"]}')}${file('0')}--x--',
          'no null there',
        );
      }
      await refuses('${field('operations', '[]')}--x--', 'one operation');
      await refuses('${field('operations', '{')}--x--', 'not valid JSON');
      await refuses('--x\r\nnonsense\r\n\r\n\r\n--x--', '');
      await refuses(
        '--x\r\nContent-Disposition: form-data; name="a\r\n\r\n\r\n--x--',
        '',
      );
      await refuses('--x\r\n${'y' * 9000}', 'headers of a part are too long');
      expect(await send(server, good), (
        200,
        '{"data":{"singleUpload":{"filename":"a.txt"}}}',
      ));
    });

    test('ignores files that are not in the map', () async {
      final server = await start();
      final (status, text) = await send(
        server,
        '${field('operations', operations)}${field('map', places)}'
        '${file('9')}${file('0')}${file('0', 'second')}--x--',
      );
      expect(status, 200);
      expect(text, contains('a.txt'));
    });

    test('limits the size of files and of the operation', () async {
      final server = await start(
        limits: const MockLimits(uploadBytes: 100000, bodyBytes: 1000),
      );
      String body(String content, [String more = '']) =>
          '${field('operations', operations)}'
          '${field('map', '$places$more')}${file('0', content)}--x--';
      expect((await send(server, body('y' * 90000))).$1, 200);
      final (status, text) = await send(server, body('y' * 110000));
      expect(status, 413);
      expect(text, contains('100000 bytes'));
      final (long, reason) = await send(server, body('y', ' ' * 2000));
      expect(long, 413);
      expect(reason, contains('1000 bytes'));
    });

    test('goes on when a client leaves in the middle of a file', () async {
      final server = await start();
      for (var i = 0; i < 3; i++) {
        final socket = await Socket.connect('127.0.0.1', server.port);
        socket.write(
          'POST /graphql HTTP/1.1\r\nHost: 127.0.0.1\r\nContent-Length: 90000\r\n'
          'Content-Type: multipart/form-data; boundary=x\r\n\r\n'
          '${field('operations', operations)}${field('map', places)}--x\r\n',
        );
        await socket.flush();
        socket.destroy();
      }
      expect((await send(server, good)).$1, 200);
    });

    test('refuses files from websites that are not allowed', () async {
      const app = {'origin': 'https://app.example.com'};
      const other = {'origin': 'https://other.example.com'};
      final open = await start();
      expect((await send(open, good, headers: other)).$1, 200);
      final some = await start(origins: ['https://app.example.com']);
      expect((await send(some, good)).$1, 200);
      expect((await send(some, good, headers: app)).$1, 200);
      for (final headers in [
        other,
        {'origin': 'null'},
      ]) {
        final (status, text) = await send(some, good, headers: headers);
        expect(status, 403);
        expect(text, contains(r'\"origins\"'));
      }
      final none = await start(origins: []);
      expect((await send(none, good, headers: app)).$1, 403);
      final own = {'origin': 'http://127.0.0.1:${none.port}'};
      expect((await send(none, good, headers: own)).$1, 200);
    });
  });

  test('parts are the same for every size of chunks', () async {
    final random = Random(1);
    final contents = [
      <int>[],
      utf8.encode('\r\n--bound\r\n--\r\n--boundarX'),
      [for (var i = 0; i < 2000; i++) random.nextInt(256)],
      utf8.encode('\r\n\r\n'),
    ];
    final body = [
      ...utf8.encode('before\r\n'),
      for (final (i, content) in contents.indexed) ...[
        ...utf8.encode('--boundary\r\nName: $i\r\nOther:x:y\r\n\r\n'),
        ...content,
        ...utf8.encode('\r\n'),
      ],
      ...utf8.encode('--boundary--\r\nafter'),
    ];
    for (final size in [1, 2, 3, 7, 11, 64, 1000, body.length]) {
      final reader = MultipartReader(
        Stream.fromIterable([
          for (var i = 0; i < body.length; i += size)
            body.sublist(i, min(i + size, body.length)),
        ]),
        'boundary',
      );
      for (final (i, content) in contents.indexed) {
        expect(await reader.next(), {'name': '$i', 'other': 'x:y'});
        if (i == 1) continue; // Unread parts are skipped.
        final bytes = BytesBuilder();
        await reader.read(bytes.add);
        expect(bytes.takeBytes(), content, reason: 'chunks of $size');
      }
      expect(await reader.next(), isNull);
    }
  });
}
