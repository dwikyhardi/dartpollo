import 'dart:convert';
import 'dart:io';

import 'package:build/build.dart';
import 'package:build_test/build_test.dart';
import 'package:dartpollo_generator/builder.dart';
import 'package:dartpollo_playground/bridge.dart';
import 'package:gql/language.dart';

/// The compiled file the page ships.
const String compiledGenerator = '../src/playground/generated/generator.js';

const String repository = '../..';

/// One configuration and the files it refers to.
class Case {
  Case(this.name, this.buildYaml, this.files);

  final String name;
  final String buildYaml;
  final Map<String, String> files;

  Map<String, Object?> get request => {'buildYaml': buildYaml, 'files': files};
}

/// Fails when the compiled file is missing or older than its sources, so the
/// tests never describe a different version than the page ships.
void requireFreshGenerator() {
  const build = 'Run `npm --prefix docs run build:generator` first.';
  final compiled = File(compiledGenerator);
  if (!compiled.existsSync()) throw StateError('Nothing compiled. $build');
  final built = compiled.lastModifiedSync();
  final sources = [
    for (final path in const [
      'lib',
      'web',
      '$repository/packages/dartpollo_annotation/lib',
      '$repository/packages/dartpollo_generator/lib',
    ])
      ...Directory(path).listSync(recursive: true).whereType<File>(),
    File('$repository/tool/introspection.dart'),
  ];
  for (final source in sources) {
    if (source.lastModifiedSync().isAfter(built)) {
      throw StateError('${source.path} changed after compiling. $build');
    }
  }
  // Pub updates the time of the lockfile without changing it, so this compares
  // the copy that the build keeps.
  final lockfile = File('${compiled.parent.path}/pubspec.lock');
  if (!lockfile.existsSync() ||
      lockfile.readAsStringSync() != File('pubspec.lock').readAsStringSync()) {
    throw StateError('pubspec.lock changed after compiling. $build');
  }
}

/// The page's examples and option changes, written by the page's own code.
List<Case> pageCases() {
  final result = Process.runSync(
    'node',
    ['test/page_cases.ts'],
    stdoutEncoding: utf8,
    stderrEncoding: utf8,
  );
  if (result.exitCode != 0) throw StateError('${result.stderr}');
  return [
    for (final item
        in (jsonDecode(result.stdout as String) as List)
            .cast<Map<String, dynamic>>())
      Case(
        item['name'] as String,
        item['buildYaml'] as String,
        (item['files'] as Map<String, dynamic>).cast<String, String>(),
      ),
  ];
}

/// A checked-in example, with the build.yaml the repository ships for it.
Case repositoryCase(
  String directory, {
  Map<String, String> extra = const {},
  String Function(String yaml)? edit,
}) {
  final root = Directory('$repository/$directory');
  final yaml = File('${root.path}/build.yaml').readAsStringSync();
  return Case(directory, edit?.call(yaml) ?? yaml, {
    for (final file in root.listSync(recursive: true).whereType<File>())
      if (file.path.endsWith('.graphql') && !file.path.contains('/.dart_tool/'))
        file.path.substring(root.path.length + 1): file.readAsStringSync(),
    ...extra,
  });
}

/// GitHub's example, on the hand-written schema subset.
Case githubCase() => repositoryCase(
  'packages/dartpollo/example/github',
  extra: {
    'github.schema.graphql': File(
      'test/github_subset.graphql',
    ).readAsStringSync(),
    'lib/graphql/repository_scalars.graphql': File(
      'test/github_scalars.graphql',
    ).readAsStringSync(),
  },
  edit: (yaml) =>
      '${yaml.trimRight()}\n'
      '            - schema: github.schema.graphql\n'
      '              queries_glob: lib/graphql/repository_scalars.graphql\n',
);

/// Runs the real builder inside `build_runner`'s own build. Null when it fails.
/// Adds the text of every document in the generated code to [documents].
Future<Map<String, String>?> realBuild(
  Case input, {
  List<String>? documents,
}) async {
  final result = await testBuilder(
    GraphQLQueryBuilder(BuilderOptions(builderOptions(input.buildYaml)))
      ..onBuild = (library) {
        documents?.addAll(library.queries.map((q) => printNode(q.document)));
      },
    {for (final file in input.files.entries) 'app|${file.key}': file.value},
    rootPackage: 'app',
    flattenOutput: true,
    onLog: (_) {},
  );
  if (!result.succeeded) return null;
  return {
    for (final id in result.outputs)
      id.path: result.readerWriter.testing.readString(id),
  };
}

/// Runs the compiled generator in Node, one response per request.
Future<List<Map<String, dynamic>>> runCompiled(
  List<Map<String, Object?>> requests,
) async {
  final process = await Process.start('node', [
    'test/js_runner.cjs',
    compiledGenerator,
  ]);
  process.stdin.write(jsonEncode(requests));
  final [output, errors, _] = await Future.wait<String>([
    process.stdout.transform(utf8.decoder).join(),
    process.stderr.transform(utf8.decoder).join(),
    process.stdin.close().then((_) => ''),
  ]);
  if (await process.exitCode != 0) throw StateError(errors);
  return (jsonDecode(output) as List).cast<Map<String, dynamic>>();
}

/// `path: content` for a bridge response.
Map<String, String> contents(Map<String, dynamic> response) => {
  for (final output
      in (response['outputs'] as List).cast<Map<String, dynamic>>())
    output['path'] as String: output['content'] as String,
};

/// A response as the page receives it, without the runner's timing.
Map<String, dynamic> asJson(Map<String, Object?> response) =>
    (jsonDecode(jsonEncode(response)) as Map<String, dynamic>)
      ..remove('id')
      ..remove('milliseconds');
