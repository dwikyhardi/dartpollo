import 'package:dartpollo_generator/generator/fragment_processor.dart';
import 'package:gql/ast.dart';
import 'package:gql/language.dart';
import 'package:test/test.dart';

void main() {
  group('FragmentProcessor', () {
    group('extractFragments', () {
      test('should return empty set when selectionSet is null', () {
        final result = FragmentProcessor.extractFragments(null, []);
        expect(result, isEmpty);
      });

      test('should return empty set when selectionSet has no fragments', () {
        final selectionSet =
            parseString('''
          {
            field1
            field2
          }
        ''').definitions.first
                as OperationDefinitionNode;

        final result = FragmentProcessor.extractFragments(
          selectionSet.selectionSet,
          [],
        );
        expect(result, isEmpty);
      });

      test('should extract fragment spreads from selection set', () {
        final document = parseString('''
          fragment TestFragment on User {
            id
            name
          }
          
          query {
            user {
              ...TestFragment
            }
          }
        ''');

        final fragment = document.definitions
            .whereType<FragmentDefinitionNode>()
            .first;
        final operation = document.definitions
            .whereType<OperationDefinitionNode>()
            .first;

        final result = FragmentProcessor.extractFragments(
          operation.selectionSet,
          [fragment],
        );

        expect(result, hasLength(1));
        expect(result.first.name.value, equals('TestFragment'));
      });

      test('should extract nested fragments recursively', () {
        final document = parseString('''
          fragment UserDetails on User {
            id
            name
          }
          
          fragment UserWithDetails on User {
            email
            ...UserDetails
          }
          
          query {
            user {
              ...UserWithDetails
            }
          }
        ''');

        final fragments = document.definitions
            .whereType<FragmentDefinitionNode>()
            .toList();
        final operation = document.definitions
            .whereType<OperationDefinitionNode>()
            .first;

        final result = FragmentProcessor.extractFragments(
          operation.selectionSet,
          fragments,
        );

        expect(result, hasLength(2));
        final fragmentNames = result.map((f) => f.name.value).toSet();
        expect(fragmentNames, containsAll(['UserDetails', 'UserWithDetails']));
      });

      test('should handle inline fragments', () {
        final document = parseString('''
          fragment TestFragment on User {
            id
          }
          
          query {
            node {
              ... on User {
                name
                ...TestFragment
              }
            }
          }
        ''');

        final fragment = document.definitions
            .whereType<FragmentDefinitionNode>()
            .first;
        final operation = document.definitions
            .whereType<OperationDefinitionNode>()
            .first;

        final result = FragmentProcessor.extractFragments(
          operation.selectionSet,
          [fragment],
        );

        expect(result, hasLength(1));
        expect(result.first.name.value, equals('TestFragment'));
      });

      test('should handle multiple fragment spreads', () {
        final document = parseString('''
          fragment UserBasics on User {
            id
            name
          }
          
          fragment UserDetails on User {
            email
            phone
          }
          
          query {
            user {
              ...UserBasics
              ...UserDetails
            }
          }
        ''');

        final fragments = document.definitions
            .whereType<FragmentDefinitionNode>()
            .toList();
        final operation = document.definitions
            .whereType<OperationDefinitionNode>()
            .first;

        final result = FragmentProcessor.extractFragments(
          operation.selectionSet,
          fragments,
        );

        expect(result, hasLength(2));
        final fragmentNames = result.map((f) => f.name.value).toSet();
        expect(fragmentNames, containsAll(['UserBasics', 'UserDetails']));
      });

      test(
        'should handle fragments that reference non-existent fragments gracefully',
        () {
          final document = parseString('''
          query {
            user {
              ...NonExistentFragment
            }
          }
        ''');

          final operation = document.definitions
              .whereType<OperationDefinitionNode>()
              .first;

          final result = FragmentProcessor.extractFragments(
            operation.selectionSet,
            [], // No fragments available
          );

          expect(result, isEmpty);
        },
      );
    });
  });
}
