import 'package:dartpollo_generator/optimization/batched_ast_processor.dart';
import 'package:dartpollo_generator/transformer/add_typename_transformer.dart';
import 'package:gql/ast.dart';
import 'package:test/test.dart';

void main() {
  group('BatchedASTProcessor Error Handling', () {
    late BatchedASTProcessor processor;

    setUp(() {
      processor = BatchedASTProcessor();
    });

    group('Input Validation', () {
      test(
        'should throw BatchValidationError for document with no definitions',
        () {
          const document = DocumentNode();
          final transformers = [AppendTypename('__typename')];

          expect(
            () => processor.processBatch([document], transformers),
            throwsA(
              isA<BatchValidationError>()
                  .having(
                    (e) => e.validationType,
                    'validationType',
                    'document_structure',
                  )
                  .having(
                    (e) => e.message,
                    'message',
                    contains('has no definitions'),
                  ),
            ),
          );
        },
      );
    });
  });
}
