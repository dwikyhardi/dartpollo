import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:build/build.dart';
import 'package:build_test/build_test.dart';
import 'package:dartpollo_annotation/schema/schema_options.dart';
import 'package:dartpollo_generator/builder.dart';
import 'package:dartpollo_generator/generator/data/data.dart';
import 'package:dartpollo_generator/generator/ephemeral_data.dart';
import 'package:dartpollo_generator/visitor/type_definition_node_visitor.dart';
import 'package:gql/ast.dart';
import 'package:logging/logging.dart';
import 'package:test/test.dart';

/// Compares two LibraryDefinitions structurally, ignoring naming differences
/// caused by the auto-generated output path (e.g. `**` prefix vs query name prefix).
void _assertLibraryDefinitionsMatch(
  LibraryDefinition actual,
  LibraryDefinition expected,
) {
  // Same basename
  expect(actual.basename, expected.basename, reason: 'basename should match');

  // Same number of queries
  final actualQueries = actual.queries.toList();
  final expectedQueries = expected.queries.toList();
  expect(
    actualQueries.length,
    expectedQueries.length,
    reason: 'query count should match',
  );

  // Sort both lists by operationName so order doesn't matter
  actualQueries.sort((a, b) => a.operationName.compareTo(b.operationName));
  expectedQueries.sort((a, b) => a.operationName.compareTo(b.operationName));

  for (var qi = 0; qi < expectedQueries.length; qi++) {
    final actualQuery = actualQueries[qi];
    final expectedQuery = expectedQueries[qi];

    // Same number of classes
    final actualClasses = actualQuery.classes.toList();
    final expectedClasses = expectedQuery.classes.toList();
    expect(
      actualClasses.length,
      expectedClasses.length,
      reason: 'class count should match for query $qi',
    );

    // Same generateHelpers
    expect(
      actualQuery.generateHelpers,
      expectedQuery.generateHelpers,
      reason: 'generateHelpers should match for query $qi',
    );

    for (var ci = 0; ci < expectedClasses.length; ci++) {
      final actualClass = actualClasses[ci];
      final expectedClass = expectedClasses[ci];

      // Compare class type (ClassDefinition vs EnumDefinition vs FragmentClassDefinition)
      expect(
        actualClass.runtimeType,
        expectedClass.runtimeType,
        reason: 'class type should match for query $qi class $ci',
      );

      if (expectedClass is ClassDefinition && actualClass is ClassDefinition) {
        // Compare non-typename properties by name
        final actualPropNames = actualClass.properties
            .where((p) => !p.isResolveType)
            .map((p) => p.name.name)
            .toSet();
        final expectedPropNames = expectedClass.properties
            .where((p) => !p.isResolveType)
            .map((p) => p.name.name)
            .toSet();
        expect(
          actualPropNames,
          expectedPropNames,
          reason:
              'non-typename property names should match for class ${expectedClass.name.namePrintable}',
        );

        // Compare isInput
        expect(
          actualClass.isInput,
          expectedClass.isInput,
          reason:
              'isInput should match for class ${expectedClass.name.namePrintable}',
        );

        // Compare factoryPossibilities count
        expect(
          actualClass.factoryPossibilities.length,
          expectedClass.factoryPossibilities.length,
          reason:
              'factoryPossibilities count should match for class ${expectedClass.name.namePrintable}',
        );

        // Compare mixins count
        expect(
          actualClass.mixins.length,
          expectedClass.mixins.length,
          reason:
              'mixins count should match for class ${expectedClass.name.namePrintable}',
        );
      }
    }
  }
}

/// `UPDATE_GOLDENS=1 dart test -j 1 test/query_generator` rewrites the inline
/// goldens in place instead of comparing them.
final bool _update = Platform.environment.containsKey('UPDATE_GOLDENS');

bool _updateGolden(String golden, String actual) {
  for (final file in Directory(
    'test/query_generator',
  ).listSync(recursive: true).whereType<File>()) {
    final source = file.readAsStringSync();
    if (source.contains(golden)) {
      file.writeAsStringSync(source.replaceFirst(golden, actual));
    }
  }
  return true;
}

Future<TestBuilderResult> testGenerator({
  required String query,
  required LibraryDefinition libraryDefinition,
  required String generatedFile,
  required String schema,
  String namingScheme = 'pathedWithTypes',
  bool appendTypeName = false,
  bool generateHelpers = false,
  Map<String, dynamic> builderOptionsMap = const {},
  Map<String, Object> sourceAssetsMap = const {},
}) {
  Logger.root.level = Level.INFO;

  final anotherBuilder =
      graphQLQueryBuilder(
          BuilderOptions({
            if (!generateHelpers) 'generate_helpers': false,
            'generate_queries': false,
            'schema_mapping': [
              {
                'schema': 'api.schema.graphql',
                'queries_glob': 'queries/**.graphql',
                'naming_scheme': namingScheme,
                'append_type_name': appendTypeName,
              },
            ],
            ...builderOptionsMap,
          }),
        )
        ..onBuild = expectAsync1((definition) {
          log.fine(definition);
          final definitionForComparison = LibraryDefinition(
            basename: definition.basename,
            queries: definition.queries,
            customImports: definition.customImports,
          );
          _assertLibraryDefinitionsMatch(
            definitionForComparison,
            libraryDefinition,
          );
        });

  return testBuilder(
    anotherBuilder,
    {
      'a|api.schema.graphql': schema,
      'a|queries/query.graphql': query,
      ...sourceAssetsMap,
    },
    outputs: {
      'a|lib/__generated__/**.graphql.dart': _update
          ? predicate<List<int>>(
              (bytes) => _updateGolden(generatedFile, utf8.decode(bytes)),
            )
          : generatedFile,
    },
    onLog: print,
  );
}

Future<TestBuilderResult> testNaming({
  required String query,
  required String schema,
  required List<String> expectedNames,
  required String namingScheme,
}) {
  final anotherBuilder =
      graphQLQueryBuilder(
          BuilderOptions({
            'generate_helpers': false,
            'generate_queries': false,
            'schema_mapping': [
              {
                'schema': 'api.schema.graphql',
                'queries_glob': 'queries/**.graphql',
                'naming_scheme': namingScheme,
              },
            ],
          }),
        )
        ..onBuild = expectAsync1((definition) {
          final names = definition.queries.first.classes
              .map((e) => e.name.namePrintable)
              .toSet();
          log.fine(names);
          expect(names.toSet(), equals(expectedNames.toSet()));
        });

  return testBuilder(
    anotherBuilder,
    {
      'a|api.schema.graphql': schema,
      'a|queries/query.graphql': query,
    },
    outputs: {
      'a|lib/__generated__/**.graphql.dart': anything,
    },
    onLog: print,
  );
}

/// A root [Context] with nothing generated yet.
Context testContext(
  DocumentNode schema,
  TypeDefinitionNodeVisitor typeVisitor, {
  GeneratorOptions? options,
  SchemaMap? schemaMap,
}) => Context(
  schema: schema,
  typeDefinitionNodeVisitor: typeVisitor,
  options: options ?? GeneratorOptions(),
  schemaMap: schemaMap ?? SchemaMap(),
  path: [],
  currentType: null,
  currentFieldName: null,
  currentClassName: null,
  generatedClasses: [],
  inputsClasses: [],
  fragments: [],
  usedEnums: {},
  usedInputObjects: {},
  log: false,
);

/// Builds [assets] with the default options and gives the generated library.
Future<String> generateText(Map<String, String> assets) async {
  late String generated;
  await testBuilder(
    graphQLQueryBuilder(
      const BuilderOptions({
        'schema_mapping': [
          {
            'schema': 'api.schema.graphql',
            'queries_glob': 'queries/**.graphql',
          },
        ],
      }),
    ),
    assets,
    outputs: {
      'a|lib/__generated__/**.graphql.dart': decodedMatches(
        predicate<String>((text) {
          generated = text;
          return true;
        }),
      ),
    },
  );
  return generated;
}

/// Collects the value of every text in a document.
class Texts extends RecursiveVisitor {
  final texts = <String>[];

  @override
  void visitStringValueNode(StringValueNode node) => texts.add(node.value);
}

/// Runs [program] and gives the text that its `main` sends to the port.
Future<String> runProgram(String program) async {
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
