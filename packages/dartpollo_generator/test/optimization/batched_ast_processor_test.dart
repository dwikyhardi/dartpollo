import 'package:dartpollo_generator/optimization/batched_ast_processor.dart';
import 'package:dartpollo_generator/transformer/add_typename_transformer.dart';
import 'package:gql/ast.dart';
import 'package:test/test.dart';

/// Mock transformer for testing mixed transformer scenarios
class MockTransformer extends TransformingVisitor {
  MockTransformer(this.fieldToAdd);
  final String fieldToAdd;

  @override
  OperationDefinitionNode visitOperationDefinitionNode(
    OperationDefinitionNode node,
  ) {
    return OperationDefinitionNode(
      type: node.type,
      name: node.name,
      variableDefinitions: node.variableDefinitions,
      directives: node.directives,
      span: node.span,
      selectionSet: SelectionSetNode(
        selections: <SelectionNode>[
          ...node.selectionSet.selections,
          FieldNode(name: NameNode(value: fieldToAdd)),
        ],
      ),
    );
  }
}

void main() {
  group('BatchedASTProcessor AppendTypename Support', () {
    late BatchedASTProcessor processor;

    setUp(() {
      processor = BatchedASTProcessor();
    });

    group('AppendTypename Transformation in Isolation', () {
      test(
        'should process multiple documents with AppendTypename transformer',
        () async {
          final transformers = [AppendTypename('__typename')];
          final documents = [
            _createSimpleQuery('Query1'),
            _createSimpleQuery('Query2'),
            _createSimpleQuery('Query3'),
          ];

          final results = await processor.processBatch(documents, transformers);

          expect(results, hasLength(3));

          for (var i = 0; i < results.length; i++) {
            final operation =
                results[i].definitions.first as OperationDefinitionNode;
            final selections = operation.selectionSet.selections;

            // Each should have the original field plus the __typename field
            expect(selections, hasLength(2));

            // Check that __typename field was added to each
            final typenameField = selections.whereType<FieldNode>().firstWhere(
              (field) => field.name.value == '__typename',
            );
            expect(typenameField.name.value, equals('__typename'));
          }
        },
      );

      test('should handle nested selections with AppendTypename', () async {
        final transformers = [AppendTypename('__typename')];
        final documents = [_createNestedQuery()];

        final results = await processor.processBatch(documents, transformers);

        expect(results, hasLength(1));

        final operation =
            results.first.definitions.first as OperationDefinitionNode;
        final selections = operation.selectionSet.selections;

        // Should have user field and __typename field
        expect(selections, hasLength(2));

        // Check that __typename field was added at root level
        final typenameField = selections.whereType<FieldNode>().firstWhere(
          (field) => field.name.value == '__typename',
        );
        expect(typenameField.name.value, equals('__typename'));

        // Check nested field is preserved
        final userField = selections.whereType<FieldNode>().firstWhere(
          (field) => field.name.value == 'user',
        );
        expect(userField.selectionSet, isNotNull);

        final nestedSelections = userField.selectionSet!.selections;
        expect(
          nestedSelections.map((s) => (s as FieldNode).name.value),
          ['id', 'name', '__typename'],
        );
      });

      test('should handle custom typename field name', () async {
        final transformers = [AppendTypename('customTypename')];
        final documents = [_createSimpleQuery()];

        final results = await processor.processBatch(documents, transformers);

        final operation =
            results.first.definitions.first as OperationDefinitionNode;
        final selections = operation.selectionSet.selections;

        // Check that custom typename field was added
        final typenameField = selections.whereType<FieldNode>().firstWhere(
          (field) => field.name.value == 'customTypename',
        );
        expect(typenameField.name.value, equals('customTypename'));
      });

      test('should deduplicate existing typename fields', () async {
        final transformers = [AppendTypename('__typename')];
        final documents = [_createQueryWithExistingTypename()];

        final results = await processor.processBatch(documents, transformers);

        final operation =
            results.first.definitions.first as OperationDefinitionNode;
        final selections = operation.selectionSet.selections;

        // Should still have only 2 fields (test and __typename), not 3
        expect(selections, hasLength(2));

        // Should have exactly one __typename field
        final typenameFields = selections
            .whereType<FieldNode>()
            .where((field) => field.name.value == '__typename')
            .toList();
        expect(typenameFields, hasLength(1));
      });
    });

    group('AppendTypename Combined with Other Transformers', () {
      test('should handle multiple transformers with AppendTypename', () async {
        final transformers = [
          MockTransformer('field1'),
          MockTransformer('field2'),
          AppendTypename('__typename'),
        ];
        final documents = [_createSimpleQuery()];

        final results = await processor.processBatch(documents, transformers);

        final operation =
            results.first.definitions.first as OperationDefinitionNode;
        final selections = operation.selectionSet.selections;

        // Should have test, field1, field2, and __typename fields
        expect(selections, hasLength(4));

        // Verify all fields are present
        final fieldNames = selections
            .whereType<FieldNode>()
            .map((field) => field.name.value)
            .toSet();
        expect(
          fieldNames,
          containsAll(['test', 'field1', 'field2', '__typename']),
        );
      });

      test('should handle AppendTypename before other transformers', () async {
        final transformers = [
          AppendTypename('__typename'),
          MockTransformer('mockField'),
        ];
        final documents = [_createSimpleQuery()];

        final results = await processor.processBatch(documents, transformers);

        final operation =
            results.first.definitions.first as OperationDefinitionNode;
        final selections = operation.selectionSet.selections;

        // Should have test, __typename, and mockField fields
        expect(selections, hasLength(3));

        // Verify all fields are present
        final fieldNames = selections
            .whereType<FieldNode>()
            .map((field) => field.name.value)
            .toSet();
        expect(fieldNames, containsAll(['test', '__typename', 'mockField']));
      });
    });

    group('Fragment Processing with AppendTypename', () {
      test('should process multiple fragments with AppendTypename', () async {
        final transformers = [AppendTypename('__typename')];
        final fragments = [
          _createSimpleFragment('Fragment1'),
          _createSimpleFragment('Fragment2', 'Post'),
          _createSimpleFragment('Fragment3', 'Comment'),
        ];

        final results = await processor.processFragmentsBatch(
          fragments,
          transformers,
        );

        expect(results, hasLength(3));

        for (var i = 0; i < results.length; i++) {
          final fragment = results[i];
          final selections = fragment.selectionSet.selections;

          // Each should have the original field plus the __typename field
          expect(selections, hasLength(2));

          // Check that __typename field was added to each
          final typenameField = selections.whereType<FieldNode>().firstWhere(
            (field) => field.name.value == '__typename',
          );
          expect(typenameField.name.value, equals('__typename'));
        }
      });

      test('should preserve fragment name and type condition', () async {
        final transformers = [AppendTypename('__typename')];
        final originalFragment = _createSimpleFragment();
        final fragments = [originalFragment];

        final results = await processor.processFragmentsBatch(
          fragments,
          transformers,
        );

        final transformedFragment = results.first;

        // Fragment name should be preserved
        expect(transformedFragment.name.value, equals('TestFragment'));

        // Type condition should be preserved
        expect(transformedFragment.typeCondition.on.name.value, equals('User'));
      });

      test('should handle nested fragments with AppendTypename', () async {
        final transformers = [AppendTypename('__typename')];
        final fragments = [_createNestedFragment()];

        final results = await processor.processFragmentsBatch(
          fragments,
          transformers,
        );

        final fragment = results.first;
        final selections = fragment.selectionSet.selections;

        // AppendTypename adds __typename at the top level of fragments
        // so we get id, profile, and __typename
        expect(selections, hasLength(3));

        // Check nested field is preserved
        final profileField = selections.whereType<FieldNode>().firstWhere(
          (field) => field.name.value == 'profile',
        );
        expect(profileField.selectionSet, isNotNull);

        final nestedSelections = profileField.selectionSet!.selections;
        expect(
          nestedSelections.map((s) => (s as FieldNode).name.value),
          ['name', 'email', '__typename'],
        );
      });

      test('should deduplicate an existing typename in a fragment', () async {
        const fragment = FragmentDefinitionNode(
          name: NameNode(value: 'F'),
          typeCondition: TypeConditionNode(
            on: NamedTypeNode(name: NameNode(value: 'User')),
          ),
          selectionSet: SelectionSetNode(
            selections: [
              FieldNode(name: NameNode(value: '__typename')),
              FieldNode(name: NameNode(value: 'id')),
            ],
          ),
        );

        final results = await processor.processFragmentsBatch(
          [fragment],
          [AppendTypename('__typename')],
        );

        final names = results.single.selectionSet.selections
            .whereType<FieldNode>()
            .map((field) => field.name.value);
        expect(names, ['__typename', 'id']);
      });
    });

    group('Error Handling and Validation', () {
      test(
        'should handle empty fragments with AppendTypename gracefully',
        () async {
          final transformers = [AppendTypename('__typename')];
          final fragments = [_createEmptyFragment()];

          final results = await processor.processFragmentsBatch(
            fragments,
            transformers,
          );

          expect(results, hasLength(1));
          final fragment = results.first;
          expect(fragment.name.value, 'EmptyFragment');

          // Empty fragment stays empty - AppendTypename doesn't add to empty selections
          expect(fragment.selectionSet.selections, isEmpty);
        },
      );

      test('should handle empty document list gracefully', () {
        final transformers = [AppendTypename('__typename')];
        final documents = <DocumentNode>[];

        // With validation enabled, empty documents should throw an error
        expect(
          () => processor.processBatch(documents, transformers),
          throwsA(isA<BatchValidationError>()),
        );
      });

      test('should handle empty fragment list gracefully', () async {
        final transformers = [AppendTypename('__typename')];
        final fragments = <FragmentDefinitionNode>[];

        final results = await processor.processFragmentsBatch(
          fragments,
          transformers,
        );

        expect(results, isEmpty);
      });

      test('should handle empty transformer list gracefully', () {
        final transformers = <TransformingVisitor>[];
        final documents = [_createSimpleQuery()];

        // With validation enabled, empty transformers should throw an error
        expect(
          () => processor.processBatch(documents, transformers),
          throwsA(isA<BatchValidationError>()),
        );
      });
    });
  });
}

// Helper functions to create test data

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

DocumentNode _createNestedQuery() {
  return const DocumentNode(
    definitions: [
      OperationDefinitionNode(
        type: OperationType.query,
        name: NameNode(value: 'NestedQuery'),
        selectionSet: SelectionSetNode(
          selections: [
            FieldNode(
              name: NameNode(value: 'user'),
              selectionSet: SelectionSetNode(
                selections: [
                  FieldNode(name: NameNode(value: 'id')),
                  FieldNode(name: NameNode(value: 'name')),
                ],
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

DocumentNode _createQueryWithExistingTypename() {
  return const DocumentNode(
    definitions: [
      OperationDefinitionNode(
        type: OperationType.query,
        name: NameNode(value: 'QueryWithTypename'),
        selectionSet: SelectionSetNode(
          selections: [
            FieldNode(name: NameNode(value: 'test')),
            FieldNode(name: NameNode(value: '__typename')),
          ],
        ),
      ),
    ],
  );
}

FragmentDefinitionNode _createSimpleFragment([
  String name = 'TestFragment',
  String type = 'User',
]) {
  return FragmentDefinitionNode(
    name: NameNode(value: name),
    typeCondition: TypeConditionNode(
      on: NamedTypeNode(name: NameNode(value: type)),
    ),
    selectionSet: const SelectionSetNode(
      selections: [
        FieldNode(name: NameNode(value: 'id')),
      ],
    ),
  );
}

FragmentDefinitionNode _createNestedFragment() {
  return const FragmentDefinitionNode(
    name: NameNode(value: 'NestedFragment'),
    typeCondition: TypeConditionNode(
      on: NamedTypeNode(name: NameNode(value: 'User')),
    ),
    selectionSet: SelectionSetNode(
      selections: [
        FieldNode(name: NameNode(value: 'id')),
        FieldNode(
          name: NameNode(value: 'profile'),
          selectionSet: SelectionSetNode(
            selections: [
              FieldNode(name: NameNode(value: 'name')),
              FieldNode(name: NameNode(value: 'email')),
            ],
          ),
        ),
      ],
    ),
  );
}

FragmentDefinitionNode _createEmptyFragment() {
  return const FragmentDefinitionNode(
    name: NameNode(value: 'EmptyFragment'),
    typeCondition: TypeConditionNode(
      on: NamedTypeNode(name: NameNode(value: 'User')),
    ),
    selectionSet: SelectionSetNode(),
  );
}
