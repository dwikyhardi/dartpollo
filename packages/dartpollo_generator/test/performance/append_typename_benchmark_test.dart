import 'dart:developer' as developer;

import 'package:dartpollo_generator/optimization/batched_ast_processor.dart';
import 'package:dartpollo_generator/transformer/add_typename_transformer.dart';
import 'package:gql/ast.dart';
import 'package:logging/logging.dart';
import 'package:test/test.dart';

/// Performance benchmarking tests for AppendTypename functionality
/// These tests measure processing time, memory usage, and cache efficiency
/// for batched vs individual AppendTypename transformations
void main() {
  group('AppendTypename Performance Benchmarks', () {
    late BatchedASTProcessor batchedProcessor;

    setUp(() {
      batchedProcessor = BatchedASTProcessor();
      Logger.root.level =
          Level.SEVERE; // Minimize logging noise during benchmarks
    });

    tearDown(() {
      batchedProcessor.clearCaches();
    });

    group('Processing Time Benchmarks', () {
      test(
        'batched AppendTypename matches individual runs and reuses its cache',
        () async {
          // Create a substantial set of documents for meaningful performance comparison
          final documents = <DocumentNode>[];

          // Add 200 simple queries
          for (var i = 0; i < 200; i++) {
            documents.add(_createSimpleQuery('SimpleQuery$i'));
          }

          // Add 100 complex nested queries
          for (var i = 0; i < 100; i++) {
            documents.add(_createComplexNestedQuery('ComplexQuery$i'));
          }

          // Add 50 queries with multiple operations
          for (var i = 0; i < 50; i++) {
            documents.add(_createMultiOperationQuery('MultiQuery$i'));
          }

          final transformers = [AppendTypename('__typename')];

          // Measure individual processing time (baseline)
          final individualTimes = <int>[];
          late List<DocumentNode> firstIndividualResults;
          for (var run = 0; run < 3; run++) {
            final stopwatch = Stopwatch()..start();
            final individualResults = <DocumentNode>[];

            for (final doc in documents) {
              individualResults.add(
                _processDocumentIndividually(doc, transformers),
              );
            }

            stopwatch.stop();
            individualTimes.add(stopwatch.elapsedMilliseconds);

            // Validate results for first run
            if (run == 0) {
              expect(individualResults.length, equals(documents.length));
              _validateAppendTypenameResults(individualResults, '__typename');
              firstIndividualResults = individualResults;
            }
          }

          // Clear caches to ensure fair comparison
          batchedProcessor.clearCaches();

          // Measure batched processing time
          final batchedTimes = <int>[];
          final batchedRuns = <List<DocumentNode>>[];
          for (var run = 0; run < 3; run++) {
            final stopwatch = Stopwatch()..start();
            final batchedResults = await batchedProcessor.processBatch(
              documents,
              transformers,
            );
            stopwatch.stop();
            batchedTimes.add(stopwatch.elapsedMilliseconds);
            batchedRuns.add(batchedResults);

            // Validate results for first run
            if (run == 0) {
              expect(batchedResults.length, equals(documents.length));
              _validateAppendTypenameResults(batchedResults, '__typename');
            }
          }

          // Calculate performance metrics
          final avgIndividualTime =
              individualTimes.reduce((a, b) => a + b) / individualTimes.length;
          final avgBatchedTime =
              batchedTimes.reduce((a, b) => a + b) / batchedTimes.length;
          final performanceImprovement =
              (avgIndividualTime - avgBatchedTime) / avgIndividualTime * 100;

          developer.log(
            'AppendTypename Processing Time Benchmark:',
            level: Level.INFO.value,
            name: 'BENCHMARK',
          );
          developer.log(
            '  Documents processed: ${documents.length}',
            level: Level.INFO.value,
            name: 'BENCHMARK',
          );
          developer.log(
            '  Individual processing: ${avgIndividualTime.toStringAsFixed(2)}ms (avg)',
            level: Level.INFO.value,
            name: 'BENCHMARK',
          );
          developer.log(
            '  Batched processing: ${avgBatchedTime.toStringAsFixed(2)}ms (avg)',
            level: Level.INFO.value,
            name: 'BENCHMARK',
          );
          developer.log(
            '  Performance improvement: ${performanceImprovement.toStringAsFixed(1)}%',
            level: Level.INFO.value,
            name: 'BENCHMARK',
          );

          // Times of a few milliseconds vary by chance and could stop a release
          // on main, so they are only logged. This checks what they rest on.
          expect(batchedRuns.first, firstIndividualResults);
          expect(batchedRuns[1], same(batchedRuns.first));
          expect(batchedRuns[2], same(batchedRuns.first));
        },
      );
    });
  });
}

// Helper functions for individual processing (baseline comparison)

DocumentNode _processDocumentIndividually(
  DocumentNode document,
  List<TransformingVisitor> transformers,
) {
  var result = document;
  for (final transformer in transformers) {
    result = _applyTransformerToDocument(result, transformer);
  }
  return result;
}

DocumentNode _applyTransformerToDocument(
  DocumentNode document,
  TransformingVisitor transformer,
) {
  final transformedDefinitions = <DefinitionNode>[];

  for (final definition in document.definitions) {
    if (definition is OperationDefinitionNode) {
      transformedDefinitions.add(
        transformer.visitOperationDefinitionNode(definition),
      );
    } else if (definition is FragmentDefinitionNode) {
      transformedDefinitions.add(
        transformer.visitFragmentDefinitionNode(definition),
      );
    } else {
      transformedDefinitions.add(definition);
    }
  }

  return DocumentNode(
    definitions: transformedDefinitions,
    span: document.span,
  );
}

// Validation functions

void _validateAppendTypenameResults(
  List<DocumentNode> documents,
  String typeName,
) {
  for (final doc in documents) {
    for (final definition in doc.definitions) {
      if (definition is OperationDefinitionNode) {
        _validateOperationHasTypename(definition, typeName);
      } else if (definition is FragmentDefinitionNode) {
        _validateFragmentHasTypename(definition, typeName);
      }
    }
  }
}

void _validateOperationHasTypename(
  OperationDefinitionNode operation,
  String typeName,
) {
  final hasTypename = operation.selectionSet.selections
      .whereType<FieldNode>()
      .any((field) => field.name.value == typeName);

  expect(hasTypename, isTrue, reason: 'Operation should have $typeName field');
}

void _validateFragmentHasTypename(
  FragmentDefinitionNode fragment,
  String typeName,
) {
  final hasTypename = fragment.selectionSet.selections
      .whereType<FieldNode>()
      .any((field) => field.name.value == typeName);

  expect(hasTypename, isTrue, reason: 'Fragment should have $typeName field');
}

// Test data creation functions

DocumentNode _createSimpleQuery([String name = 'TestQuery']) {
  return DocumentNode(
    definitions: [
      OperationDefinitionNode(
        type: OperationType.query,
        name: NameNode(value: name),
        selectionSet: const SelectionSetNode(
          selections: [
            FieldNode(name: NameNode(value: 'user')),
            FieldNode(name: NameNode(value: 'id')),
          ],
        ),
      ),
    ],
  );
}

DocumentNode _createComplexNestedQuery([String name = 'ComplexQuery']) {
  return DocumentNode(
    definitions: [
      OperationDefinitionNode(
        type: OperationType.query,
        name: NameNode(value: name),
        selectionSet: const SelectionSetNode(
          selections: [
            FieldNode(
              name: NameNode(value: 'user'),
              selectionSet: SelectionSetNode(
                selections: [
                  FieldNode(name: NameNode(value: 'id')),
                  FieldNode(name: NameNode(value: 'name')),
                  FieldNode(
                    name: NameNode(value: 'profile'),
                    selectionSet: SelectionSetNode(
                      selections: [
                        FieldNode(name: NameNode(value: 'bio')),
                        FieldNode(name: NameNode(value: 'avatar')),
                        FieldNode(
                          name: NameNode(value: 'settings'),
                          selectionSet: SelectionSetNode(
                            selections: [
                              FieldNode(name: NameNode(value: 'theme')),
                              FieldNode(name: NameNode(value: 'notifications')),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  FieldNode(
                    name: NameNode(value: 'posts'),
                    selectionSet: SelectionSetNode(
                      selections: [
                        FieldNode(name: NameNode(value: 'id')),
                        FieldNode(name: NameNode(value: 'title')),
                        FieldNode(name: NameNode(value: 'content')),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

DocumentNode _createMultiOperationQuery([String name = 'MultiQuery']) {
  return DocumentNode(
    definitions: [
      OperationDefinitionNode(
        type: OperationType.query,
        name: NameNode(value: '${name}Query'),
        selectionSet: const SelectionSetNode(
          selections: [
            FieldNode(name: NameNode(value: 'users')),
          ],
        ),
      ),
      OperationDefinitionNode(
        type: OperationType.mutation,
        name: NameNode(value: '${name}Mutation'),
        selectionSet: const SelectionSetNode(
          selections: [
            FieldNode(name: NameNode(value: 'createUser')),
          ],
        ),
      ),
    ],
  );
}
