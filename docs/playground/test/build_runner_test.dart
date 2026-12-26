@Timeout(Duration(minutes: 10))
library;

import 'dart:io';

import 'package:test/test.dart';

import 'support.dart';

/// Runs `dart run build_runner build --force-jit` in a real package, on this checkout's
/// generator, and compares the files on disk with what the page shows.
void main() {
  final cases = [
    repositoryCase('docs/examples/developer-guide'),
    repositoryCase('packages/dartpollo/example/pokemon'),
    githubCase(),
    ...pageCases().where((c) => c.name.startsWith('example ')),
  ];
  late final Directory package;
  late final List<Map<String, dynamic>> compiled;

  Future<void> dart(List<String> arguments) async {
    final result = await Process.run(
      Platform.resolvedExecutable,
      arguments,
      workingDirectory: package.path,
    );
    if (result.exitCode != 0) {
      fail('dart ${arguments.join(' ')}\n${result.stdout}${result.stderr}');
    }
  }

  setUpAll(() async {
    requireFreshGenerator();
    compiled = await runCompiled([for (final c in cases) c.request]);
    package = Directory.systemTemp.createTempSync('dartpollo-playground-');
    final packages = Directory(
      '$repository/packages',
    ).absolute.uri.normalizePath().toFilePath();
    // The custom scalar example imports its converter from this package name.
    File('${package.path}/pubspec.yaml').writeAsStringSync('''
name: dartpollo_developer_guide
publish_to: none
environment:
  sdk: ^3.10.0
dependencies:
  dartpollo: {path: ${packages}dartpollo}
  equatable: ^2.0.8
  gql: ^1.0.1
  json_annotation: ^4.12.0
dev_dependencies:
  build_runner: ^2.10.0
  dartpollo_generator: {path: ${packages}dartpollo_generator}
  json_serializable: ^6.11.0
dependency_overrides:
  dartpollo_annotation: {path: ${packages}dartpollo_annotation}
''');
    await dart(['pub', 'get']);
  });
  tearDownAll(() => package.deleteSync(recursive: true));

  for (final (index, input) in cases.indexed) {
    test(input.name, () async {
      for (final name in ['lib', 'graphql']) {
        final old = Directory('${package.path}/$name');
        if (old.existsSync()) old.deleteSync(recursive: true);
      }
      final files = {
        'build.yaml': input.buildYaml,
        'lib/graphql/account_id.dart': File(
          '$repository/docs/examples/developer-guide/lib/graphql/account_id.dart',
        ).readAsStringSync(),
        ...input.files,
      };
      for (final MapEntry(key: path, value: text) in files.entries) {
        File('${package.path}/$path')
          ..createSync(recursive: true)
          ..writeAsStringSync(text);
      }
      await dart(['run', 'build_runner', 'build', '--force-jit']);

      final shown = contents(compiled[index]);
      expect(shown, isNotEmpty);
      for (final MapEntry(key: path, value: text) in shown.entries) {
        expect(File('${package.path}/$path').readAsStringSync(), text);
        final serializers = path.replaceFirst('.dart', '.g.dart');
        expect(File('${package.path}/$serializers').existsSync(), isTrue);
      }
      await dart(['analyze', '--no-fatal-warnings', 'lib']);
    });
  }
}
