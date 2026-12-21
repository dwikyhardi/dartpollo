import 'dart:convert';
import 'dart:isolate';

import 'package:code_builder/code_builder.dart';
import 'package:dartpollo_generator/generator/data/data.dart';
import 'package:dartpollo_generator/generator/print_helpers.dart';
import 'package:gql/ast.dart';
import 'package:gql/language.dart';
import 'package:test/test.dart';

/// Text that gql's printer writes without escapes, in every place a document
/// holds text: variable defaults, arguments, lists, objects and block strings.
const _operation = r'''
query Q(
  $a: String = "q\"uote \\ back\nline \t\r \u0001 é 🎉 $x ${y} it's",
  $b: String = """  lead "quoted" \""" x""",
  $c: In = {text: "q\"\\", list: ["a\"b"]}
) {
  f(t: "q\"uote \\ back\nline", l: ["a\"b", """  block "x" """], in: {text: "\\\n"})
}
''';

class _Texts extends RecursiveVisitor {
  final texts = <String>[];

  @override
  void visitStringValueNode(StringValueNode node) => texts.add(node.value);
}

List<String> _texts(DocumentNode document) =>
    (_Texts()..visitDocumentNode(document)).texts;

/// Runs the generated declarations and gives the document as gql prints it.
/// `HttpLink` and `DioLink` send this text.
Future<String> _sent(String declarations) async {
  final program =
      '''
import 'dart:isolate';
import 'package:dartpollo_annotation/dartpollo_annotation.dart';
import 'package:gql/ast.dart';
import 'package:gql/language.dart';
$declarations
void main(List<String> _, SendPort port) => port.send(printNode(Q_QUERY_DOCUMENT));
''';
  final port = ReceivePort();
  await Isolate.spawnUri(
    Uri.dataFromString(
      program,
      mimeType: 'application/dart',
      encoding: utf8,
    ),
    [],
    port.sendPort,
    onError: port.sendPort,
    packageConfig: await Isolate.packageConfig,
  );
  final answer = await port.first;
  port.close();
  return answer is String ? answer : throw StateError('$answer');
}

void main() {
  final source = parseString(_operation);

  for (final optimize in [false, true]) {
    test(
      'the server reads the text of the operation '
      '(optimize_document_nodes: $optimize)',
      () async {
        final code = generateQuerySpec(
          QueryDefinition(
            name: QueryName(name: 'Q'),
            operationName: 'Q',
            document: source,
          ),
          optimizeDocumentNodes: optimize,
        ).accept(DartEmitter()).toString();
        final sent = await _sent(code);

        expect(_texts(parseString(sent)), _texts(source));
      },
    );
  }
}
