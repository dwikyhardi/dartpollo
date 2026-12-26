// Runs every test file of the current package in one test process.
//
// `dart test` compiles and loads each test file by itself. In
// dartpollo_generator, with 90 files, that costs more than the tests do. This
// writes one file that imports them all, runs it and deletes it.
//
// Pull requests use it. A push to main still runs plain `dart test`, which
// catches a test that only passes because of state another file left behind.
//
//     cd packages/dartpollo_generator
//     dart ../../tool/test_bundled.dart [arguments for dart test]
import 'dart:io';

Future<void> main(List<String> arguments) async {
  final bundle = Directory('test/.bundle');
  if (bundle.existsSync()) bundle.deleteSync(recursive: true);
  final files = [
    for (final entry in Directory('test').listSync(recursive: true))
      if (entry is File && entry.path.endsWith('_test.dart'))
        entry.uri.pathSegments.skip(1).join('/'),
  ]..sort();

  // An annotation such as @Tags or @TestOn applies to a file that is run by
  // itself. It would be ignored here without a word.
  final annotation = RegExp(
    r'^@(Tags|TestOn|Timeout|Skip|Retry|OnPlatform)\(',
    multiLine: true,
  );
  final annotated = files.where(
    (file) => annotation.hasMatch(File('test/$file').readAsStringSync()),
  );
  if (files.isEmpty || annotated.isNotEmpty) {
    stderr.writeln(
      files.isEmpty
          ? 'No test files in ${Directory.current.path}/test'
          : 'These files have an annotation that a bundle ignores: '
                '${annotated.join(', ')}',
    );
    exitCode = 1;
    return;
  }

  final source = StringBuffer("import 'package:test/test.dart';\n");
  for (final (index, file) in files.indexed) {
    source.writeln("import '../$file' as t$index;");
  }
  source.writeln('void main() {');
  for (final (index, file) in files.indexed) {
    source.writeln("  group('$file', t$index.main);");
  }
  source.writeln('}');

  try {
    File('${bundle.path}/all_test.dart')
      ..createSync(recursive: true)
      ..writeAsStringSync('$source');
    final tests = await Process.start(Platform.resolvedExecutable, [
      'test',
      ...arguments,
      '${bundle.path}/all_test.dart',
    ], mode: ProcessStartMode.inheritStdio);
    exitCode = await tests.exitCode;
  } finally {
    bundle.deleteSync(recursive: true);
  }
}
