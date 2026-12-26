import 'package:dartpollo_generator/optimization/batched_ast_processor.dart';
import 'package:dartpollo_generator/transformer/add_typename_transformer.dart';
import 'package:gql/ast.dart';
import 'package:test/test.dart';

void main() {
  group('Batched AppendTypename Integration Tests', () {
    late BatchedASTProcessor batchedProcessor;

    setUp(() {
      batchedProcessor = BatchedASTProcessor();
    });

    tearDown(() {
      batchedProcessor.clearCaches();
    });

    test('should handle fragments with AppendTypename correctly', () async {
      final fragments = [
        _createFragmentWithExistingTypename('ProfileFragment', 'Profile'),
      ];
      final transformers = [AppendTypename('__typename')];

      // Process individually
      final individualResults = <FragmentDefinitionNode>[];
      for (final fragment in fragments) {
        final result = _processFragmentIndividually(fragment, transformers);
        individualResults.add(result);
      }

      // Process in batch
      final batchedResults = await batchedProcessor.processFragmentsBatch(
        fragments,
        transformers,
      );

      // Compare results
      expect(batchedResults.length, equals(individualResults.length));
      for (var i = 0; i < batchedResults.length; i++) {
        expect(batchedResults[i], individualResults[i]);
        _validateTypenameFieldsInFragment(batchedResults[i], '__typename');
        _validateNoDuplicateTypenameInFragment(batchedResults[i], '__typename');
      }
    });

    test('should handle large batch sizes efficiently', () async {
      // Create a large number of diverse documents
      final documents = <DocumentNode>[];

      // Add various types of documents
      for (var i = 0; i < 50; i++) {
        documents
          ..add(_createSimpleQuery('Query$i'))
          ..add(_createComplexNestedQuery())
          ..add(_createQueryWithFragmentSpreads());
      }

      final transformers = [AppendTypename('__typename')];

      final batchedResults = await batchedProcessor.processBatch(
        documents,
        transformers,
      );
      final individualResults = <DocumentNode>[];
      for (final doc in documents) {
        individualResults.add(_processDocumentIndividually(doc, transformers));
      }

      // Validate results are identical
      expect(batchedResults.length, equals(individualResults.length));
      for (var i = 0; i < batchedResults.length; i++) {
        expect(batchedResults[i], individualResults[i]);
      }
    });
  });
}

// Helper functions for individual processing (simulating old behavior)

/// Process a single document individually using the visitor pattern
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

/// Process a single fragment individually using the visitor pattern
FragmentDefinitionNode _processFragmentIndividually(
  FragmentDefinitionNode fragment,
  List<TransformingVisitor> transformers,
) {
  var result = fragment;

  for (final transformer in transformers) {
    result = _applyTransformerToFragment(result, transformer);
  }

  return result;
}

/// Apply a transformer to a document using the visitor pattern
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

/// Apply a transformer to a fragment using the visitor pattern
FragmentDefinitionNode _applyTransformerToFragment(
  FragmentDefinitionNode fragment,
  TransformingVisitor transformer,
) {
  return transformer.visitFragmentDefinitionNode(fragment);
}

/// Validate typename fields in a selection set
/// Note: this checks only the given level
void _validateTypenameFieldsInSelectionSet(
  SelectionSetNode selectionSet,
  String typeNameField,
) {
  // Check if typename field is present (only if there are other selections)
  if (selectionSet.selections.isNotEmpty) {
    final hasTypenameField = selectionSet.selections.whereType<FieldNode>().any(
      (field) => field.name.value == typeNameField,
    );

    expect(
      hasTypenameField,
      isTrue,
      reason:
          'Expected $typeNameField field not found in selection set with ${selectionSet.selections.length} selections',
    );
  }

  // Note: We don't recursively check nested selection sets because AppendTypename
  // handles each selection set independently through the visitor pattern
}

/// Validate that there are no duplicate typename fields in fragment
void _validateNoDuplicateTypenameInFragment(
  FragmentDefinitionNode fragment,
  String typeNameField,
) {
  _validateNoDuplicateTypenameInSelectionSet(
    fragment.selectionSet,
    typeNameField,
  );
}

/// Validate typename fields are present in fragment
void _validateTypenameFieldsInFragment(
  FragmentDefinitionNode fragment,
  String typeNameField,
) {
  _validateTypenameFieldsInSelectionSet(fragment.selectionSet, typeNameField);
}

/// Validate no duplicate typename fields in selection set
void _validateNoDuplicateTypenameInSelectionSet(
  SelectionSetNode selectionSet,
  String typeNameField,
) {
  final typenameFields = selectionSet.selections
      .whereType<FieldNode>()
      .where((field) => field.name.value == typeNameField)
      .toList();

  // Should have exactly one typename field if there are any selections
  if (selectionSet.selections.isNotEmpty) {
    expect(
      typenameFields.length,
      equals(1),
      reason:
          'Expected exactly one $typeNameField field, found ${typenameFields.length}',
    );
  }

  // Note: We don't recursively check because AppendTypename handles each level independently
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
            FieldNode(name: NameNode(value: 'test')),
          ],
        ),
      ),
    ],
  );
}

DocumentNode _createComplexNestedQuery() {
  return const DocumentNode(
    definitions: [
      OperationDefinitionNode(
        type: OperationType.query,
        name: NameNode(value: 'ComplexQuery'),
        selectionSet: SelectionSetNode(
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
                ],
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

DocumentNode _createQueryWithFragmentSpreads() {
  return const DocumentNode(
    definitions: [
      OperationDefinitionNode(
        type: OperationType.query,
        name: NameNode(value: 'QueryWithFragments'),
        selectionSet: SelectionSetNode(
          selections: [
            FieldNode(
              name: NameNode(value: 'user'),
              selectionSet: SelectionSetNode(
                selections: [
                  FragmentSpreadNode(name: NameNode(value: 'UserFields')),
                  FieldNode(
                    name: NameNode(value: 'posts'),
                    selectionSet: SelectionSetNode(
                      selections: [
                        FragmentSpreadNode(name: NameNode(value: 'PostFields')),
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

FragmentDefinitionNode _createFragmentWithExistingTypename(
  String name,
  String type,
) {
  return FragmentDefinitionNode(
    name: NameNode(value: name),
    typeCondition: TypeConditionNode(
      on: NamedTypeNode(name: NameNode(value: type)),
    ),
    selectionSet: const SelectionSetNode(
      selections: [
        FieldNode(name: NameNode(value: 'id')),
        FieldNode(name: NameNode(value: '__typename')), // Already has typename
        FieldNode(
          name: NameNode(value: 'details'),
          selectionSet: SelectionSetNode(
            selections: [
              FieldNode(name: NameNode(value: 'info')),
              // Missing typename here - should be added
            ],
          ),
        ),
      ],
    ),
  );
}
