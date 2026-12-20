import 'package:dartpollo_playground/bridge.dart';
import 'package:test/test.dart';

import 'support.dart';

/// Compares three runs of every case: the real builder inside `build_runner`'s
/// build, the bridge on the Dart VM, and the compiled file the page ships.
void main() {
  final cases = [
    repositoryCase('docs/examples/developer-guide'),
    repositoryCase('packages/dartpollo/example/pokemon'),
    githubCase(),
    ...pageCases(),
    Case(
      'several files per glob, global fragments and enum conversion',
      r'''
targets:
  $default:
    builders:
      dartpollo_generator|dartpollo:
        options:
          fragments_glob: fragments/**.graphql
          convert_enum_to_string: true
          schema_mapping:
            - schema: schema.graphql
              queries_glob: lib/queries/*.graphql
              fragments_glob: lib/mine/*.graphql
              append_type_name: true
''',
      {
        'schema.graphql':
            'enum E { A B } type T { e: E! n: String } type Query { t: T }',
        'lib/queries/b.graphql': 'query B { t { ...Global } }',
        'lib/queries/a.graphql': 'query A { t { ...Global ...Mine } }',
        'lib/mine/m.graphql': 'fragment Mine on T { n }',
        'fragments/z/g.graphql': 'fragment Global on T { e }',
      },
    ),
  ];
  late final List<Map<String, dynamic>> compiled;

  setUpAll(() async {
    requireFreshGenerator();
    compiled = await runCompiled([for (final c in cases) c.request]);
  });

  for (final (index, input) in cases.indexed) {
    test(input.name, () async {
      final documents = <String>[];
      final expected = await realBuild(input, documents: documents);
      final onVm = asJson(await generate(input.buildYaml, input.files));
      expect(asJson(compiled[index]), onVm, reason: 'JavaScript against VM');
      if (expected == null) {
        expect(onVm['error'], isNotNull, reason: 'the real builder failed');
      } else {
        expect(onVm['error'], isNull);
        expect(contents(compiled[index]), expected);
        expect(expected, isNotEmpty);
        expect(
          [for (final o in onVm['operations'] as List) (o as Map)['text']],
          documents,
          reason: 'Run sends the documents of the generated code',
        );
      }
    });
  }
}
