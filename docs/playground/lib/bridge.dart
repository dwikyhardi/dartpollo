import 'dart:async';
import 'dart:convert';

import 'package:build/build.dart';
import 'package:dart_style/dart_style.dart';
import 'package:dartpollo_annotation/schema/schema_options.dart';
import 'package:dartpollo_generator/builder.dart';
import 'package:dartpollo_generator/generator/fragment_processor.dart';
import 'package:dartpollo_generator/generator/graphql_helpers.dart';
import 'package:dartpollo_generator/generator/graphql_source.dart';
import 'package:dartpollo_generator/generator/helpers.dart'
    show graphqlStringContent;
import 'package:dartpollo_generator/optimization/batched_ast_processor.dart';
import 'package:dartpollo_generator/services/generation_service.dart';
import 'package:dartpollo_generator/transformer/add_typename_transformer.dart';
import 'package:dartpollo_generator/visitor/type_definition_node_visitor.dart';
import 'package:glob/glob.dart';
import 'package:gql/ast.dart';
import 'package:gql/language.dart';
import 'package:yaml/yaml.dart';

import 'problem.dart';

/// Above this many characters the readable view is skipped: formatting takes
/// far longer than generating.
const int maxReadableLength = 400000;

/// Runs the real `dartpollo_generator|dartpollo` builder over in-memory files.
///
/// [buildYaml] is the `build.yaml` a project would contain, and [files] maps
/// package-relative paths to their text. The result is JSON-ready:
///
/// - `outputs`: `{path, content, readable}`, where `content` is exactly what
///   `build_runner` writes and `readable` is the same code laid out by
///   `dart_style`, or null when that is not possible.
/// - `operations`: `{name, type, text}`, the documents to send to a server.
/// - `error`: null, or `{message, path, line, column, scalar}`.
Future<Map<String, Object?>> generate(
  String buildYaml,
  Map<String, String> files,
) async {
  final step = _MemoryBuildStep(files);
  Problem? problem;
  var operations = const <Map<String, Object?>>[];
  try {
    final options = builderOptions(buildYaml);
    operations = await _operations(GeneratorOptions.fromJson(options), files);
    // A new builder for every run: its caches assume one build.
    await GraphQLQueryBuilder(BuilderOptions(options)).build(step);
  } on Object catch (error) {
    problem = describeProblem(error, files);
  }

  return {
    'outputs': [
      if (problem == null)
        for (final MapEntry(key: path, value: content) in step.outputs.entries)
          {'path': path, 'content': content, 'readable': readable(content)},
    ],
    'operations': operations,
    'error': problem?.toJson(),
  };
}

/// Reads the builder's options the way `build_runner` does.
Map<String, dynamic> builderOptions(String buildYaml) {
  Object? node = loadYaml(buildYaml, sourceUrl: Uri.parse('build.yaml'));
  for (final key in const [
    'targets',
    r'$default',
    'builders',
    'dartpollo_generator|dartpollo',
    'options',
  ]) {
    node = node is Map ? node[key] : null;
  }
  return (node as Map? ?? const {}).map((k, v) => MapEntry(k as String, v));
}

/// Lays out generated code for reading. The generator writes
/// `// dart format off`, so this never describes the file on disk.
String? readable(String content) {
  if (content.length > maxReadableLength) return null;
  try {
    return DartFormatter(
      languageVersion: DartFormatter.latestLanguageVersion,
    ).format(content.replaceFirst('// dart format off\n', ''));
  } on Object {
    return null;
  }
}

/// The documents the generated code would send, available even when the
/// generator stops, for example because a scalar is not mapped yet.
Future<List<Map<String, Object?>>> _operations(
  GeneratorOptions options,
  Map<String, String> files,
) async {
  List<DocumentNode> parse(String? glob) => [
    if (glob != null)
      for (final path in _matching(files, glob))
        parseGraphQL(files[path]!, url: path),
  ];

  try {
    return [
      for (final map in options.schemaMapping)
        ...await _mappingOperations(
          map,
          mergeSchemas(parse(map.schema)),
          parse(map.queriesGlob),
          [...parse(options.fragmentsGlob), ...parse(map.fragmentsGlob)],
        ),
    ];
  } on Object {
    // The builder reports the same problem, with its location.
    return const [];
  }
}

Future<List<Map<String, Object?>>> _mappingOperations(
  SchemaMap map,
  DocumentNode schema,
  List<DocumentNode> documents,
  List<DocumentNode> fragmentDocuments,
) async {
  var prepared = documents;
  var shared = fragmentDocuments
      .expand((d) => d.definitions)
      .whereType<FragmentDefinitionNode>()
      .toList();
  if (map.appendTypeName) {
    // The builder's own processor, because it does not add the field everywhere.
    final processor = BatchedASTProcessor();
    final transformers = [
      AppendTypename(
        map.typeNameField,
        subscriptionType: subscriptionTypeName(schema),
      ),
    ];
    prepared = await processor.processBatch(prepared, transformers);
    shared = await processor.processFragmentsBatch(shared, transformers);
  }
  final types = TypeDefinitionNodeVisitor();
  schema.accept(types);
  List<DefinitionNode> toSend(Iterable<DefinitionNode> definitions) =>
      definitionsToSend(definitions.toList(), schema, types);
  final definitions = toSend(prepared.expand((d) => d.definitions));
  final fragments = [
    ...definitions.whereType<FragmentDefinitionNode>(),
    ...toSend(shared).cast<FragmentDefinitionNode>(),
  ];

  return [
    for (final operation
        in definitions.whereType<OperationDefinitionNode>().map(
          (operation) => GenerationService.named(operation, map.queriesGlob!),
        ))
      {
        'name': operation.name?.value,
        'type': operation.type.name,
        'text': printNode(
          transform(
            DocumentNode(
              definitions: [
                operation,
                ...FragmentProcessor.extractFragments(
                  operation.selectionSet,
                  fragments,
                ),
              ],
            ),
            [_SendableText()],
          ),
        ),
      },
  ];
}

/// Text values with the escapes they need inside a GraphQL string.
///
/// gql's `printNode` writes a text value as it is, so a quote, a backslash or
/// a line break would reach the server as a syntax error or as other text.
/// Block strings become normal strings, because `printNode` reindents them.
class _SendableText extends TransformingVisitor {
  @override
  StringValueNode visitStringValueNode(StringValueNode node) => StringValueNode(
    value: graphqlStringContent(node.value),
    isBlock: false,
  );
}

/// `build_runner` returns matches sorted by path, and that order decides the
/// order of the generated classes.
List<String> _matching(Map<String, String> files, String glob) =>
    files.keys.where(Glob(glob).matches).toList()..sort();

/// The four [BuildStep] members the builder uses, backed by a map.
class _MemoryBuildStep implements BuildStep {
  _MemoryBuildStep(this._files);

  final Map<String, String> _files;
  final Map<String, String> outputs = {};

  @override
  AssetId get inputId => AssetId('playground', r'lib/$lib$');

  @override
  Stream<AssetId> findAssets(Glob glob) => Stream.fromIterable(
    _matching(_files, glob.pattern).map((path) => AssetId('playground', path)),
  );

  @override
  Future<String> readAsString(AssetId id, {Encoding encoding = utf8}) async =>
      _files[id.path]!;

  @override
  Future<void> writeAsString(
    AssetId id,
    FutureOr<String> contents, {
    Encoding encoding = utf8,
  }) async => outputs[id.path] = await contents;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
