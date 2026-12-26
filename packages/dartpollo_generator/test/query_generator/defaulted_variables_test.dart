import 'dart:convert';

import 'package:build/build.dart';
import 'package:build_test/build_test.dart';
import 'package:json_serializable/builder.dart';
import 'package:test/test.dart';

import '../helpers.dart';

/// Builds [schema] and [query] with dartpollo and then json_serializable, and
/// gives the generated library as one file.
Future<String> _build(String schema, String query) async {
  final library = (await generateText({
    'a|api.schema.graphql': schema,
    'a|queries/query.graphql': query,
  })).replaceFirst(RegExp("part '[^']*';"), "part 'q.g.dart';");

  late String part;
  // json_serializable resolves the imports of the library.
  final readerWriter = TestReaderWriter(rootPackage: 'a');
  await readerWriter.testing.loadIsolateSources();
  await testBuilder(
    jsonSerializable(BuilderOptions.empty),
    {'a|lib/q.dart': library},
    readerWriter: readerWriter,
    outputs: {
      'a|lib/q.json_serializable.g.part': decodedMatches(
        predicate<String>((text) {
          part = text;
          return true;
        }),
      ),
    },
  );
  // One file for the isolate, without the part directive and the part header.
  return '${library.replaceFirst("part 'q.g.dart';", '')}\n'
      '${part.replaceFirst(RegExp("part of[^;]*;"), '')}';
}

/// Runs [library] and gives the JSON of the arguments that [arguments] makes.
Future<Object?> _variables(String library, String arguments) async {
  final program =
      '''
import 'dart:isolate';
$library
void main(List<String> _, SendPort port) => port.send(jsonEncode($arguments.toJson()));
''';
  return jsonDecode(
    await runProgram(
      program.replaceFirst(
        "import 'package:dartpollo/dartpollo.dart';",
        "import 'dart:convert';\nimport 'package:dartpollo/dartpollo.dart';",
      ),
    ),
  );
}

void main() {
  test(
    'a variable with a default value is left out when it is unset',
    () async {
      final library = await _build(
        'type Query { f(first: Int, n: Int, other: Int, none: Int): Int }',
        r'''
        query Q($first: Int = 20, $n: Int! = 1, $other: Int, $none: Int = null) {
          f(first: $first, n: $n, other: $other, none: $none)
        }
      ''',
      );

      // The server uses the default of the query for what is left out.
      expect(await _variables(library, 'QArguments()'), {
        'other': null,
        'none': null,
      });
      expect(await _variables(library, 'QArguments(first: 5, n: 2)'), {
        'first': 5,
        'n': 2,
        'other': null,
        'none': null,
      });
    },
  );
}
