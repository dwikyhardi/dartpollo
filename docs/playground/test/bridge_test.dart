import 'dart:convert';

import 'package:dartpollo_playground/bridge.dart';
import 'package:gql/ast.dart';
import 'package:gql/language.dart';
import 'package:test/test.dart';

import '../../../tool/introspection.dart';
import 'support.dart';

const String schema = '''
scalar Stamp
type Repo { name: String! }
type User { id: ID! login: String! made: Stamp friend: User repo: Repo }
type Query { viewer: User! repo: Repo }
''';

/// `(name, schema, operations, fragments, message, path:line:column)`.
const List<(String, String, String, String, String, String?)> problems = [
  (
    'syntax error in the schema',
    'type Query {\n  a: ?\n}',
    '{ a }',
    '',
    'Unexpected character',
    'schema.graphql:2:6',
  ),
  (
    'syntax error after an escaped backslash',
    schema,
    r'{ viewer(s: "\\\\") ? }',
    '',
    'Unexpected character',
    'lib/graphql/a.graphql:1:21',
  ),
  (
    'operation that ends too early',
    schema,
    'query A {\n  viewer {\n    id\n',
    '',
    'the text ends here',
    'lib/graphql/a.graphql:4:1',
  ),
  (
    'syntax error in the fragments',
    schema,
    '{ viewer { id } }',
    'fragment F User { id }',
    "Expected keyword 'on'",
    'lib/graphql/f.graphql:1:12',
  ),
  (
    'unknown field, told apart from the same name on another type',
    schema,
    '{\n  repo { name }\n  viewer {\n    friend { name }\n  }\n}',
    '',
    'The type "User" has no field "name".',
    'lib/graphql/a.graphql:4:14',
  ),
  (
    'unknown field inside a fragment',
    schema,
    '{ viewer { ...F } }',
    'fragment F on User {\n  nope\n}',
    'The type "User" has no field "nope".',
    'lib/graphql/f.graphql:2:3',
  ),
  (
    'unknown variable type',
    schema,
    r'query A($x: Nope) { viewer { id } }',
    '',
    'The type "Nope" is not in the schema.',
    'lib/graphql/a.graphql:1:13',
  ),
  (
    'scalar without a Dart type',
    schema,
    '{ viewer { made } }',
    '',
    'custom scalar "Stamp"',
    'schema.graphql:3:42',
  ),
  (
    'missing root type',
    schema,
    '\nmutation M { go }',
    '',
    'no "Mutation" root type',
    'lib/graphql/a.graphql:2:10',
  ),
  (
    'missing fragment',
    schema,
    '{ viewer { id ...Gone } }',
    '',
    'The fragment "Gone"',
    'lib/graphql/a.graphql:1:18',
  ),
  (
    'fragments that spread each other',
    schema,
    '{ viewer { ...A } }',
    'fragment A on User { ...B }\nfragment B on User { ...A }',
    'spread each other in a circle',
    'lib/graphql/f.graphql:1:10',
  ),
  ('empty schema', '', '{ viewer { id } }', '', 'root type', null),
  (
    'object without a selection',
    schema,
    '{ viewer }',
    '',
    'The field "viewer" has the type "User", so it needs a selection.',
    null,
  ),
  (
    'only a fragment',
    schema,
    'fragment F on User { id }',
    '',
    'The operations need at least one query or mutation.',
    null,
  ),
  ('plain text', 'hello', 'world', '', '', 'schema.graphql:1:1'),
];

Case problemCase(
  (String, String, String, String, String, String?) problem, {
  String options = '',
}) {
  final (name, schemaText, operations, fragments, _, _) = problem;
  return Case(
    name,
    '''
targets:
  \$default:
    builders:
      dartpollo_generator|dartpollo:
        options:
          schema_mapping:
            - schema: schema.graphql
              queries_glob: lib/graphql/a.graphql
${fragments.isEmpty ? '' : '              fragments_glob: lib/graphql/f.graphql\n'}$options''',
    {
      'schema.graphql': schemaText,
      'lib/graphql/a.graphql': operations,
      if (fragments.isNotEmpty) 'lib/graphql/f.graphql': fragments,
    },
  );
}

void main() {
  setUpAll(requireFreshGenerator);

  group('a problem is described the same on the VM and in JavaScript', () {
    final cases = problems.map(problemCase).toList();
    late final List<Map<String, dynamic>> compiled;
    setUpAll(() async {
      compiled = await runCompiled([for (final c in cases) c.request]);
    });

    for (final (index, problem) in problems.indexed) {
      final (name, _, _, _, message, place) = problem;
      test(name, () async {
        final input = cases[index];
        final onVm = asJson(await generate(input.buildYaml, input.files));
        expect(asJson(compiled[index]), onVm);
        expect(await realBuild(input) == null, onVm['error'] != null);
        final error = onVm['error'] as Map<String, dynamic>;
        expect(error['message'], contains(message));
        expect(
          error['message'],
          isNot(matches('minified|TokenKind|Instance of|Exception')),
        );
        if (place != null) {
          final found = [error['path'], error['line'], error['column']];
          expect(found.join(':'), place);
        }
        expect(onVm['outputs'], isEmpty);
      });
    }
  });

  test('classes with the same name are explained, not dumped', () async {
    final input = problemCase(
      (
        '',
        schema,
        '{ viewer { id friend { login } } }',
        '',
        '',
        null,
      ),
      options: '              naming_scheme: simple\n',
    );
    final [response] = await runCompiled([input.request]);
    expect(await realBuild(input), isNull);
    final error = response['error'] as Map<String, dynamic>;
    expect(error['message'], contains('a class named "User"'));
  });

  test(
    'an unmapped scalar is named, and the operation can still run',
    () async {
      final input = problemCase(
        ('', schema, 'query A { viewer { made } }', '', '', null),
      );
      final response = await generate(input.buildYaml, input.files);
      expect((response['error']! as Map)['scalar'], 'Stamp');
      final [operation] = response['operations']! as List;
      expect((operation as Map)['name'], 'A');
      expect(operation['text'], contains('made'));
    },
  );

  test('text values in an operation reach the server unchanged', () async {
    // gql's printNode writes text values without escapes.
    const source = r'''
query A($a: String = "q\"uote \\ back\nline \u0001 é", $b: String = """  lead "x" \""" y""") {
  echo(text: "a\"b\\c\n", list: ["\"", """  block "x" """]) ...F
}
fragment F on Query { echo(text: "f\"\\") }
''';
    final input = Case('', problemCase(('', '', '', '', '', null)).buildYaml, {
      'schema.graphql':
          'type Query { echo(text: String, list: [String]): String }',
      'lib/graphql/a.graphql': source,
    });
    final response = await generate(input.buildYaml, input.files);
    final [operation] = response['operations']! as List;
    final sent = parseString((operation as Map)['text'] as String);
    expect(_Texts.of(sent), _Texts.of(parseString(source)));
  });

  test('operations carry only the fragments they use', () async {
    final input = problemCase(
      (
        '',
        schema,
        'query A { viewer { ...One } }\nquery B { repo { name } }',
        'fragment One on User { friend { ...Two } }\n'
            'fragment Two on User { id }\n'
            'fragment Unused on User { login }',
        '',
        null,
      ),
      options: '              append_type_name: true\n',
    );
    final response = await generate(input.buildYaml, input.files);
    final [a, b] = (response['operations']! as List)
        .cast<Map<String, Object?>>();
    String names(Map<String, Object?> operation) =>
        parseString(operation['text']! as String).definitions
            .map(
              (d) => switch (d) {
                OperationDefinitionNode(:final name) => name!.value,
                FragmentDefinitionNode(:final name) => name.value,
                _ => fail('unexpected $d'),
              },
            )
            .join(' ');
    expect(names(a), 'A One Two');
    expect(a['text'], contains('__typename'));
    expect(names(b), 'B');
  });

  test('the root of a subscription gets no type name', () async {
    final input = problemCase(
      (
        '',
        'schema { query: Query subscription: Events } '
            'type Query { n: Int } type Events { n: Int }',
        'subscription S { ...F }',
        'fragment F on Events { n }',
        '',
        null,
      ),
      options: '              append_type_name: true\n',
    );
    final response = await generate(input.buildYaml, input.files);
    final [operation] = (response['operations']! as List)
        .cast<Map<String, Object?>>();
    expect(operation['text'], isNot(contains('__typename')));
  });

  test('an inline fragment without a type can be sent', () async {
    final input = problemCase(
      ('', schema, '{ viewer { ... { id } } }', '', '', null),
    );
    final response = await generate(input.buildYaml, input.files);
    final [operation] = (response['operations']! as List)
        .cast<Map<String, Object?>>();
    expect(operation['text'], contains('... on User {'));
  });

  test('the files that a schema glob matches are one schema', () async {
    final input = problemCase(
      (
        '',
        '',
        'subscription S { ...F }',
        'fragment F on Events { n }',
        '',
        null,
      ),
      options: '              append_type_name: true\n',
    );
    final response = await generate(
      input.buildYaml.replaceFirst('schema.graphql', 'schema/*.graphql'),
      {
        ...input.files,
        'schema/a.graphql': 'type Query { n: Int } type Events { n: Int }',
        'schema/b.graphql': 'schema { query: Query subscription: Events }',
      },
    );
    expect(response['error'], isNull);
    final [operation] = (response['operations']! as List)
        .cast<Map<String, Object?>>();
    expect(operation['text'], isNot(contains('__typename')));
  });

  test(
    'the readable view is the same code, and the output is untouched',
    () async {
      final input = problemCase((
        '',
        schema,
        '{ viewer { id } }',
        '',
        '',
        null,
      ));
      final response = await generate(input.buildYaml, input.files);
      final [output] = (response['outputs']! as List)
          .cast<Map<String, Object?>>();
      final content = output['content']! as String;
      final view = output['readable']! as String;
      expect(content, contains('// dart format off\n'));
      expect(view, isNot(contains('// dart format off')));
      String code(String text) => text
          .replaceFirst('// dart format off\n', '')
          .replaceAll(RegExp(r'[\s,]'), '');
      expect(code(view), code(content));
    },
  );

  test('a message stays short when the input holds a huge name', () async {
    final name = 'x' * 100000;
    for (final (schemaText, operations) in [
      (schema, name),
      ('scalar $name type Query { a: $name }', '{ a }'),
    ]) {
      final input = problemCase(('', schemaText, operations, '', '', null));
      final response = await generate(input.buildYaml, input.files);
      expect(jsonEncode(response['error']).length, lessThan(1000));
    }
  });

  group('introspection', () {
    Map<String, Object?> named(String name) => {'kind': 'SCALAR', 'name': name};
    String introspection(String text) => jsonEncode({
      'data': {
        '__schema': {
          'queryType': {'name': 'Query'},
          'types': [
            {
              'kind': 'OBJECT',
              'name': 'Query',
              'description': text,
              'fields': [
                {
                  'name': 'a',
                  'description': 'x$text',
                  'args': <Object>[],
                  'type': named('String'),
                  'isDeprecated': true,
                  'deprecationReason': text,
                },
              ],
            },
          ],
          'directives': <Object>[],
        },
      },
    });

    for (final text in [
      'one line "quoted" \\ back',
      'two\nlines',
      'closes """ the string\n} type Evil { a: Int } """',
      'ends with a quote"\n"',
      'control \u0000\u0007\u001b characters\r\n\u2028 and more',
      '</script><img src=x onerror=alert(1)>',
    ]) {
      test('keeps server text inside its description: ${jsonEncode(text)}', () {
        final document = parseString(
          introspectionJsonToSdl(introspection(text)),
        );
        final [type] = document.definitions;
        expect((type as ObjectTypeDefinitionNode).name.value, 'Query');
        expect(type.fields.single.name.value, 'a');
        expect(type.description, isNotNull);
      });
    }

    test('refuses names that are not names', () {
      for (final name in ['E { a: Int } type Evil', 'a b', '', '1a', 'é']) {
        final text = introspection(
          'fine',
        ).replaceFirst('"name":"a"', '"name":${jsonEncode(name)}');
        expect(() => introspectionJsonToSdl(text), throwsFormatException);
      }
    });

    test('keeps the description of an argument that is the only one', () {
      Map<String, Object?> arg(String name, [String? description]) => {
        'name': name,
        'description': description,
        'type': named('Int'),
        'defaultValue': '1',
      };
      final Object? json = jsonDecode(introspection('fine'));
      final root = ((json! as Map)['data'] as Map)['__schema'] as Map;
      final [query as Map] = root['types'] as List;
      ((query['fields'] as List).single as Map)['args'] = [arg('x', 'about x')];
      root['directives'] = [
        {
          'name': 'one',
          'args': [arg('y', 'about\ny')],
          'locations': ['FIELD'],
        },
        {
          'name': 'two',
          'args': [arg('z')],
          'locations': ['FIELD'],
        },
      ];
      final sdl = introspectionJsonToSdl(jsonEncode(json));
      expect(sdl, contains('directive @two(z: Int = 1) on FIELD'));

      final [one, _, type] = parseString(sdl).definitions;
      final [y] = (one as DirectiveDefinitionNode).args;
      expect(y.description!.value.trim(), 'about\ny');
      final [x] = (type as ObjectTypeDefinitionNode).fields.single.args;
      expect(x.description!.value, 'about x');
    });

    test('leaves out default values that are more than one value', () {
      String sdl(String defaultValue) => introspectionJsonToSdl(
        introspection('fine').replaceFirst(
          '"args":[]',
          '"args":${jsonEncode([
            {'name': 'x', 'type': named('Int'), 'defaultValue': defaultValue},
          ])}',
        ),
      );
      for (final value in [
        '1',
        '"a b"',
        '[A, B]',
        '{a: {b: null}}',
        '-2.5e3',
      ]) {
        expect(sdl(value), contains('x: Int = $value)'));
      }
      for (final value in [
        '1, y: Int',
        '1): Int } type Evil { b(c: Int = 1',
        '1 @deprecated',
        '1 #',
        '1 } #',
        '1 }\n#',
        '1 c: Int } #',
        '1 b: Int } #',
        '1 b: Int #',
        '[object Object]]',
        '',
      ]) {
        expect(sdl(value), contains('a(x: Int): String'));
      }
    });

    test('text that is not an introspection result gives no SDL', () async {
      final responses = await runCompiled([
        for (final text in ['', '[]', '{}', '{"data":null}', '{"__schema":{}}'])
          {'introspection': text},
        {'introspection': introspection('fine')},
      ]);
      expect(responses.take(4).map((r) => r['sdl']), everyElement(isNull));
      expect(responses.last['sdl'], contains('type Query {'));
    });
  });
}

/// The text values of a document, in order.
class _Texts extends RecursiveVisitor {
  final _values = <String>[];

  static List<String> of(DocumentNode document) =>
      (_Texts()..visitDocumentNode(document))._values;

  @override
  void visitStringValueNode(StringValueNode node) => _values.add(node.value);
}
