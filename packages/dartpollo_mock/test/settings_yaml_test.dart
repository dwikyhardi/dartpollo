import 'package:dartpollo_mock/dartpollo_mock.dart';
import 'package:test/test.dart';

import 'ask.dart';
import 'schema.dart';

void main() {
  test('every option can be written in YAML', () async {
    final settings = MockSettings.fromYaml(r'''
schema: [a.graphql, b.graphql]
seed: 7
now: 2025-06-01
nullChance: 0.1
remember: false
scalars:
  Grid: {$pattern: "##"}
types:
  User:
    count: 4
    key: id
    fields:
      phone: {$oneOf: ["1", "2"]}
      email: {$like: email}
      address: {city: Solo}
    records:
      - {id: ada, name: Ada}
  Post:
    fields:
      likes: {$between: [1, 3]}
  SearchResult:
    members: [User]
operations:
  Me:
    viewer: {name: Me}
mutations:
  likePost: {action: update, type: Post, id: id, set: {status: ACTIVE}}
failures:
  - name: Slow
    operation: Me
    delay: 1.5s
    enabled: false
  - {field: User.email, error: Nope, code: X, chance: 0.5}
  - {status: 500, enabled: false}
  - {error: Partly, partial: true, enabled: false}
  - {empty: true, enabled: false}
  - {"null": true, enabled: false}
  - {timeout: 10, enabled: false}
limits:
  requestBytes: 1000
  listLength: 90
server:
  port: 4100
  path: /api
  origins: ["https://app.example.com"]
  allowedHosts: [shop.test, .dev.example.test]
  lan: true
  stateFile: state.json
  logVariables: true
''');
    expect(settings.seed, 7);
    expect(settings.today, DateTime.utc(2025, 6));
    expect(settings.nullChance, 0.1);
    expect(settings.remember, isFalse);
    expect(settings.types['User']!.count, 4);
    expect(settings.types['User']!.key, 'id');
    final [slow, field, status, partial, empty, isNull, timeout] =
        settings.failures;
    expect((slow.name, slow.operation), ('Slow', 'Me'));
    expect(slow.delay, const Duration(milliseconds: 1500));
    expect(slow.enabled, isFalse);
    expect((field.field, field.error, field.code), ('User.email', 'Nope', 'X'));
    expect(field.chance, 0.5);
    expect(status.status, 500);
    expect(partial.partial, isTrue);
    expect(empty.empty, isTrue);
    expect(isNull.isNull, isTrue);
    expect(timeout.timeout, const Duration(milliseconds: 10));
    final limits = settings.limits;
    expect((limits.requestBytes, limits.listLength), (1000, 90));
    final server = settings.server;
    expect(server.schema, ['a.graphql', 'b.graphql']);
    expect((server.port, server.path), (4100, '/api'));
    expect(server.origins, ['https://app.example.com']);
    expect(server.allowedHosts, ['shop.test', '.dev.example.test']);
    expect((server.lan, server.stateFile), (true, 'state.json'));
    expect(server.logVariables, isTrue);

    final mock = MockApi(shopSchema, settings: settings).link()
      ..useFailures(const []);
    expect(
      await mock.ask(
        'query Me { viewer { id name } users { address { city } } }',
      ),
      {
        'viewer': {'id': 'ada', 'name': 'Me'},
        'users': List.filled(4, {
          'address': {'city': 'Solo'},
        }),
      },
    );
  });

  test('an empty file and empty entries mean the defaults', () {
    expect(MockSettings.fromYaml('').seed, 1);
    expect(MockSettings.fromYaml('# nothing\n').seed, 1);
    expect(MockSettings.fromYaml('seed:\ntypes:\nfailures:\n').seed, 1);
  });

  List<String> problems(String yaml) {
    try {
      MockApi(
        shopSchema,
        settings: MockSettings.fromYaml(yaml, name: 'mock.yaml'),
      );
    } on MockSettingsException catch (e) {
      return e.problems;
    }
    return const [];
  }

  test('mistakes have a line and a hint', () {
    expect(problems('sede: 1'), [
      startsWith(
        'mock.yaml:1:1: Unknown setting "sede" at the top of the file. '
        'Did you mean "seed"?',
      ),
    ]);
    expect(problems('seed: x\nremember: 1'), [
      'mock.yaml:1:7: Expected a whole number, not "x".',
      'mock.yaml:2:11: Expected true or false, not "1".',
    ]);
    expect(problems('types:\n  User:\n    fields:\n      nme: x'), [
      'mock.yaml:4:7: Type "User" has no field "nme". Did you mean "name"?',
    ]);
    expect(problems('failures:\n  - delay: soon'), [
      'mock.yaml:2:12: Expected a time such as 500ms, 2s or 1m, not "soon".',
    ]);
    expect(
      problems('failures:\n  - operation: Me\n  - {field: naem, error: x}'),
      [
        startsWith('mock.yaml:2:5: A failure needs'),
        'mock.yaml:3:5: No type has a field "naem". Did you mean "name"?',
      ],
    );
    expect(problems(r'scalars: {Money: {$patern: "#"}}'), [
      startsWith(
        r'mock.yaml:1:18: Unknown rule "$patern". Did you mean "$pattern"?',
      ),
    ]);
    expect(problems(r'scalars: {Money: {$like: emial}}'), [
      contains('no kind of value named "emial". Did you mean "email"'),
    ]);
    expect(
      problems('server: {path: graphql, origins: [https://a.example.com/x]}'),
      [
        contains('"path" must start with "/"'),
        contains('"https://a.example.com/x" is not an origin'),
      ],
    );
    expect(problems('server: {path: /healthz}'), [
      contains('must not be "/control" or "/healthz"'),
    ]);
    // Also without "type", which is found like for the mutation itself.
    expect(
      problems('mutations: {updatePost: {action: update, set: {titel: x}}}'),
      [
        startsWith('mock.yaml:1:48: Type "Post" has no field "titel".'),
      ],
    );
    expect(problems('server: {allowedHosts: ["*", "", .com]}'), [
      startsWith('mock.yaml:1:'),
      contains('""'),
      contains('".com"'),
    ]);
    expect(problems('types: [User'), [startsWith('mock.yaml:1:')]);
    expect(problems('- a'), [contains('Expected names with values')]);
  });
}
