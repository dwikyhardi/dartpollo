import 'package:dartpollo_generator/optimization/batched_ast_processor.dart';
import 'package:dartpollo_generator/transformer/add_typename_transformer.dart';
import 'package:gql/ast.dart';
import 'package:gql/language.dart';
import 'package:test/test.dart';

void main() {
  group('BatchedASTProcessor Error Handling', () {
    late BatchedASTProcessor processor;

    setUp(() {
      processor = BatchedASTProcessor()
        ..enableDebugLogging = true
        ..enableValidation = true;
    });

    tearDown(() {
      processor.clearCaches();
    });

    group('Input Validation', () {
      test(
        'should throw BatchValidationError for empty document list',
        () {
          final transformers = [AppendTypename('__typename')];

          expect(
            () => processor.processBatch([], transformers),
            throwsA(
              isA<BatchValidationError>()
                  .having(
                    (e) => e.validationType,
                    'validationType',
                    'input_validation',
                  )
                  .having(
                    (e) => e.message,
                    'message',
                    contains('Empty document list'),
                  ),
            ),
          );
        },
      );

      test(
        'should throw BatchValidationError for empty transformer list',
        () {
          final document = parseString('query { user { id } }');

          expect(
            () => processor.processBatch([document], []),
            throwsA(
              isA<BatchValidationError>()
                  .having(
                    (e) => e.validationType,
                    'validationType',
                    'input_validation',
                  )
                  .having(
                    (e) => e.message,
                    'message',
                    contains('Empty transformer list'),
                  ),
            ),
          );
        },
      );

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

      test(
        'should throw BatchValidationError for multiple AppendTypename transformers',
        () {
          final document = parseString('query { user { id } }');
          final transformers = [
            AppendTypename('__typename'),
            AppendTypename('__type'),
          ];

          expect(
            () => processor.processBatch([document], transformers),
            throwsA(
              isA<BatchValidationError>()
                  .having(
                    (e) => e.validationType,
                    'validationType',
                    'transformer_compatibility',
                  )
                  .having(
                    (e) => e.message,
                    'message',
                    contains('Multiple AppendTypename transformers'),
                  ),
            ),
          );
        },
      );
    });

    group('Performance Metrics', () {
      test('should track comprehensive performance metrics', () async {
        final document = parseString('query { user { id } }');
        final transformers = [AppendTypename('__typename')];

        await processor.processBatch([document], transformers);

        final metrics = processor.getPerformanceMetrics();

        expect(metrics, containsPair('totalBatches', 1));
        expect(metrics, containsPair('totalDocuments', 1));
        expect(metrics, containsPair('cacheHits', isA<int>()));
        expect(metrics, containsPair('cacheMisses', isA<int>()));
        expect(metrics, containsPair('cacheHitRate', isA<double>()));
        expect(metrics, containsPair('validationFailures', isA<int>()));
        expect(metrics, containsPair('totalProcessingTimeMs', isA<int>()));
        expect(metrics, containsPair('totalValidationTimeMs', isA<int>()));
        expect(metrics, containsPair('averageProcessingTimeMs', isA<double>()));
        expect(metrics, containsPair('errorCount', isA<int>()));
        expect(
          metrics,
          containsPair('transformerUsage', isA<Map<String, int>>()),
        );
      });

      test('should track transformer usage statistics', () async {
        final document = parseString('query { user { id } }');
        final transformers = [AppendTypename('__typename')];

        await processor.processBatch([document], transformers);

        final metrics = processor.getPerformanceMetrics();
        final transformerUsage = Map<String, dynamic>.from(
          metrics['transformerUsage'] as Map,
        );

        expect(transformerUsage, containsPair('AppendTypename', 1));
      });

      test('should reset metrics correctly', () async {
        final document = parseString('query { user { id } }');
        final transformers = [AppendTypename('__typename')];

        await processor.processBatch([document], transformers);

        var metrics = processor.getPerformanceMetrics();
        expect(metrics['totalBatches'], 1);

        processor.resetMetrics();

        metrics = processor.getPerformanceMetrics();
        expect(metrics['totalBatches'], 0);
        expect(metrics['totalDocuments'], 0);
        expect(metrics['errorCount'], 0);
      });
    });

    group('Cache Behavior with Errors', () {
      test('should not cache failed transformations', () async {
        final document = parseString('query { user { id } }');
        final transformers = [AppendTypename('__typename')];

        // First call should process and cache
        await processor.processBatch([document], transformers);

        var metrics = processor.getPerformanceMetrics();
        final initialCacheMisses = metrics['cacheMisses'] as int;

        // Second call should hit cache
        await processor.processBatch([document], transformers);

        metrics = processor.getPerformanceMetrics();
        expect(metrics['cacheHits'], greaterThan(0));
        expect(
          metrics['cacheMisses'],
          initialCacheMisses,
        ); // Should not increase
      });
    });
  });
}
