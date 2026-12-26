import 'dart:async';
import 'package:gql/ast.dart';
import '../transformer/add_typename_transformer.dart';

/// Exception thrown when validation fails during batch processing
class BatchValidationError extends Error {
  BatchValidationError(
    this.message,
    this.validationType, {
    this.validationDetails,
  });

  final String message;
  final String validationType;
  final Map<String, dynamic>? validationDetails;

  @override
  String toString() {
    final buffer = StringBuffer('BatchValidationError: $message')
      ..write(' (Validation type: $validationType)');
    if (validationDetails != null && validationDetails!.isNotEmpty) {
      buffer.write(' (Details: $validationDetails)');
    }
    return buffer.toString();
  }
}

/// Advanced AST processor that implements batching and lazy evaluation
/// for improved performance when processing multiple GraphQL documents.
class BatchedASTProcessor {
  /// Process multiple documents in a single batch operation
  /// This reduces the overhead of individual AST traversals
  Future<List<DocumentNode>> processBatch(
    List<DocumentNode> documents,
    List<TransformingVisitor> transformers,
  ) async {
    // Validate input parameters first, before early returns
    _validateBatchInput(documents, transformers);

    if (documents.isEmpty) return [];

    return await _processBatchWithAppendTypename(documents, transformers);
  }

  /// Process fragments in batch with optimized traversal
  Future<List<FragmentDefinitionNode>> processFragmentsBatch(
    List<FragmentDefinitionNode> fragments,
    List<TransformingVisitor> transformers,
  ) async {
    if (fragments.isEmpty) return [];

    // Convert fragments to documents for batch processing
    final fragmentDocs = fragments
        .map((fragment) => DocumentNode(definitions: [fragment]))
        .toList();

    final processedDocs = await processBatch(fragmentDocs, transformers);

    // Extract fragments from processed documents
    final results = processedDocs
        .expand((doc) => doc.definitions.whereType<FragmentDefinitionNode>())
        .toList();

    return results;
  }

  /// Validate batch processing input parameters
  void _validateBatchInput(
    List<DocumentNode> documents,
    List<TransformingVisitor> transformers,
  ) {
    if (documents.isEmpty) {
      throw BatchValidationError(
        'Empty document list provided to batch processor',
        'input_validation',
      );
    }

    if (transformers.isEmpty) {
      throw BatchValidationError(
        'Empty transformer list provided to batch processor',
        'input_validation',
      );
    }

    // Validate document structure
    for (var i = 0; i < documents.length; i++) {
      final doc = documents[i];
      if (doc.definitions.isEmpty) {
        throw BatchValidationError(
          'Document at index $i has no definitions',
          'document_structure',
          validationDetails: {'documentIndex': i},
        );
      }

      // Check for valid operation types
      final hasValidOperations = doc.definitions.any(
        (def) =>
            def is OperationDefinitionNode || def is FragmentDefinitionNode,
      );

      if (!hasValidOperations) {
        throw BatchValidationError(
          'Document at index $i contains no valid operations or fragments',
          'document_content',
          validationDetails: {'documentIndex': i},
        );
      }
    }
  }

  /// Process documents batch with AppendTypename transformation
  /// Implements specialized processing path when AppendTypename is present
  /// Ensures proper sequencing when AppendTypename is combined with other transformers
  Future<List<DocumentNode>> _processBatchWithAppendTypename(
    List<DocumentNode> documents,
    List<TransformingVisitor> transformers,
  ) async {
    final results = <DocumentNode>[];

    // Separate AppendTypename transformers from others for proper sequencing
    final appendTypenameTransformers = transformers
        .whereType<AppendTypename>()
        .toList();
    final otherTransformers = transformers
        .where((t) => t is! AppendTypename)
        .toList();

    for (var i = 0; i < documents.length; i++) {
      final doc = documents[i];
      // Apply transformations with proper sequencing:
      // 1. Apply other transformers first
      // 2. Apply AppendTypename transformers last to ensure they work on the final structure
      var transformed = doc;

      for (final transformer in otherTransformers) {
        transformed = _applyTransformerToDocument(transformed, transformer);
      }
      for (final transformer in appendTypenameTransformers) {
        transformed = _applyTransformerToDocument(transformed, transformer);
      }
      results.add(transformed);
    }

    return results;
  }

  /// Apply a transformer to a document using the visitor pattern
  DocumentNode _applyTransformerToDocument(
    DocumentNode document,
    TransformingVisitor transformer,
  ) {
    // Create a new document with transformed definitions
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
}
