import 'package:collection/collection.dart' show IterableExtension;
import 'package:dartpollo_annotation/schema/schema_options.dart';
import 'package:dartpollo_generator/generator/data/data.dart';
import 'package:dartpollo_generator/generator/ephemeral_data.dart';
import 'package:dartpollo_generator/generator/errors.dart';
import 'package:dartpollo_generator/generator/fragment_processor.dart';
import 'package:dartpollo_generator/generator/graphql_helpers.dart' as gql;
import 'package:dartpollo_generator/generator/helpers.dart';
import 'package:dartpollo_generator/visitor/canonical_visitor.dart';
import 'package:dartpollo_generator/visitor/generator_visitor.dart';
import 'package:dartpollo_generator/visitor/typed_fragment_expander.dart';
import 'package:gql/ast.dart';

import 'file_service.dart';
import 'schema_service.dart';

/// Service responsible for coordinating the code generation process.
///
/// This service orchestrates the generation of GraphQL client code by
/// coordinating between schema operations, file operations, and various
/// code generators.
class GenerationService {
  /// Creates a new GenerationService with the required dependencies.
  ///
  /// [schemaService] handles schema operations and type lookups
  /// [fileService] handles file path operations and validation
  GenerationService({
    required this.schemaService,
    required this.fileService,
  });

  final SchemaService schemaService;
  final FileService fileService;

  /// Generates a complete library definition from GraphQL documents.
  ///
  /// This method coordinates the entire generation process:
  /// 1. Sets up the canonical visitor for enums and input objects
  /// 2. Processes fragments from all documents
  /// 3. Generates query definitions for each document
  /// 4. Merges and validates all generated classes
  /// 5. Returns a complete library definition
  ///
  /// [path] - The file path for the generated library
  /// [gqlDocs] - List of GraphQL documents to process
  /// [options] - Generator options and configuration
  /// [schemaMap] - Schema mapping configuration
  /// [fragmentsCommon] - Common fragments shared across documents
  ///
  /// Returns a [LibraryDefinition] containing all generated code
  ///
  /// Throws [MissingOperationException] if no document has an operation
  /// Throws [DuplicatedClassesException] if duplicate classes are found
  /// Throws [GenerationProcessError] if generation fails
  LibraryDefinition generateLibrary(
    String path,
    List<DocumentNode> gqlDocs,
    GeneratorOptions options,
    SchemaMap schemaMap,
    List<FragmentDefinitionNode> fragmentsCommon,
  ) {
    try {
      // Validate inputs
      if (path.isEmpty) {
        throw GenerationProcessError('Path cannot be empty');
      }
      if (gqlDocs.isEmpty) {
        throw GenerationProcessError('No GraphQL documents provided');
      }
      if (!gqlDocs.any(
        (doc) => doc.definitions.any((d) => d is OperationDefinitionNode),
      )) {
        throw const MissingOperationException();
      }

      // Set up canonical visitor for enums and input objects
      final canonicalVisitor = CanonicalVisitor(
        context: Context(
          schema: schemaService.schema,
          typeDefinitionNodeVisitor: schemaService.typeVisitor,
          options: options,
          schemaMap: schemaMap,
          path: [],
          currentType: null,
          currentFieldName: null,
          currentClassName: null,
          generatedClasses: [],
          inputsClasses: [],
          fragments: [],
          usedEnums: {},
          usedInputObjects: {},
        ),
      );

      schemaService.schema.accept(canonicalVisitor);

      // Extract fragments from all documents
      final documentFragments = gqlDocs
          .map((doc) => doc.definitions.whereType<FragmentDefinitionNode>())
          .expand((e) => e)
          .toList();

      // Create documents without fragments for processing
      final documentsWithoutFragments = gqlDocs.map((doc) {
        return DocumentNode(
          definitions: doc.definitions
              .where((e) => e is! FragmentDefinitionNode)
              .toList(),
          span: doc.span,
        );
      }).toList();

      // Generate query definitions for each document
      final queryDefinitions = documentsWithoutFragments
          .map(
            (doc) => generateDefinitions(
              path: path,
              document: doc,
              options: options,
              schemaMap: schemaMap,
              fragmentsCommon: [
                ...documentFragments,
                ...fragmentsCommon,
              ],
              canonicalVisitor: canonicalVisitor,
            ),
          )
          .expand((e) => e)
          .toList();

      // Validate and merge all generated classes
      final allClassesNames = queryDefinitions
          .expand((def) => def.classes)
          .toList();

      _validateAndMergeDuplicateClasses(allClassesNames);

      // Extract basename and custom imports
      final basename = FileService.extractBasename(path);
      final customImports = schemaService.extractCustomImports(options);

      return LibraryDefinition(
        basename: basename,
        queries: queryDefinitions,
        customImports: customImports,
        schemaMap: schemaMap,
      );
    } on Object catch (e, stackTrace) {
      Error.throwWithStackTrace(
        _documentedError(e, path, gqlDocs.length),
        stackTrace,
      );
    }
  }

  /// [error] itself when it is of a documented type.
  Object _documentedError(Object error, String path, int documents) =>
      error is GenerationProcessError ||
          error is DuplicatedClassesException ||
          error is MissingRootTypeException ||
          error is MissingFragmentException ||
          error is MissingOperationException ||
          error is MissingScalarConfigurationException ||
          error is InvalidTypeUseException
      ? error
      : GenerationProcessError(
          'Failed to generate library: $error',
          context: 'Path: $path, Documents: $documents',
          suggestion: 'Check your GraphQL documents and schema for errors',
        );

  /// Generates query definitions from a single GraphQL document.
  ///
  /// This method processes a single document and generates all necessary
  /// query definitions, handling fragments and operations appropriately.
  ///
  /// [path] - The file path for context
  /// [document] - The GraphQL document to process
  /// [options] - Generator options and configuration
  /// [schemaMap] - Schema mapping configuration
  /// [fragmentsCommon] - Common fragments to include
  /// [canonicalVisitor] - Pre-configured canonical visitor
  ///
  /// Returns an iterable of [QueryDefinition] objects
  ///
  /// Throws [MissingRootTypeException] if root type is not found
  /// Throws [GenerationProcessError] if generation fails
  Iterable<QueryDefinition> generateDefinitions({
    required String path,
    required DocumentNode document,
    required GeneratorOptions options,
    required SchemaMap schemaMap,
    required List<FragmentDefinitionNode> fragmentsCommon,
    required CanonicalVisitor canonicalVisitor,
  }) {
    try {
      return [
        for (final operation
            in document.definitions.whereType<OperationDefinitionNode>())
          _generateSingleQueryDefinition(
            path: path,
            document: document,
            operation: operation,
            options: options,
            schemaMap: schemaMap,
            fragmentsCommon: fragmentsCommon,
            canonicalVisitor: canonicalVisitor,
          ),
      ];
    } on Object catch (e, stackTrace) {
      Error.throwWithStackTrace(_documentedError(e, path, 1), stackTrace);
    }
  }

  /// The path of the file that [selectionSet] was read from.
  static String? _fileOf(SelectionSetNode selectionSet) {
    for (final selection in selectionSet.selections) {
      final file = switch (selection) {
        FieldNode(:final name) ||
        FragmentSpreadNode(:final name) => switch (name.span?.sourceUrl) {
          final url? => Uri.decodeFull(url.path),
          _ => null,
        },
        InlineFragmentNode(:final selectionSet) => _fileOf(selectionSet),
        _ => null,
      };
      if (file != null) return file;
    }
    return null;
  }

  /// [operation] with a name. Without one of its own it gets the name of the
  /// file it was read from, or of [path]. Its classes have that name, and
  /// servers need the name of the request in the document.
  static OperationDefinitionNode named(
    OperationDefinitionNode operation,
    String path,
  ) {
    if (operation.name != null) return operation;
    final file = _fileOf(operation.selectionSet) ?? path;
    final basename = FileService.extractBasename(file).split('.').first;
    return OperationDefinitionNode(
      type: operation.type,
      name: NameNode(
        // A file name can have characters that a GraphQL name cannot have.
        value: basename.replaceAll(RegExp(r'^(?=\d)|\W'), '_'),
      ),
      variableDefinitions: operation.variableDefinitions,
      directives: operation.directives,
      selectionSet: operation.selectionSet,
      span: operation.span,
    );
  }

  /// Generates a single query definition from an operation.
  QueryDefinition _generateSingleQueryDefinition({
    required String path,
    required DocumentNode document,
    required OperationDefinitionNode operation,
    required GeneratorOptions options,
    required SchemaMap schemaMap,
    required List<FragmentDefinitionNode> fragmentsCommon,
    required CanonicalVisitor canonicalVisitor,
  }) {
    // Prepare definitions for this operation
    final namedOperation = named(operation, path);
    final definitions = [
      for (final definition in document.definitions)
        if (definition == operation)
          namedOperation
        else if (definition is! OperationDefinitionNode)
          definition,
    ];

    // Add required fragments
    if (fragmentsCommon.isNotEmpty) {
      final fragmentsOperation = FragmentProcessor.extractFragments(
        operation.selectionSet,
        fragmentsCommon,
      );
      definitions.addAll(fragmentsOperation);
    }

    // Determine operation details
    final operationName = namedOperation.name!.value;

    final (rootTypeName, suffix) = _determineRootTypeAndSuffix(operation);
    final parentType = _findParentType(rootTypeName);

    // Create query name
    final name = QueryName.fromPath(
      path: createPathName([
        ClassName(name: operationName),
        ClassName(name: parentType.name.value),
      ], schemaMap.namingScheme),
    );

    final classDefinitions = TypedFragmentExpander(
      schemaService.typeVisitor,
      definitions,
      isSimpleNaming: schemaMap.namingScheme == NamingScheme.simple,
    ).expand(parentType.name.value);

    // Create context for generation
    final context = Context(
      schema: schemaService.schema,
      typeDefinitionNodeVisitor: schemaService.typeVisitor,
      options: options,
      schemaMap: schemaMap,
      path: [
        TypeName(name: operationName),
        TypeName(name: parentType.name.value),
      ],
      currentType: parentType,
      currentFieldName: null,
      currentClassName: null,
      generatedClasses: [],
      inputsClasses: [],
      fragments: classDefinitions.whereType<FragmentDefinitionNode>().toList(),
      usedEnums: {},
      usedInputObjects: {},
    );

    // Generate the query definition
    final visitor = GeneratorVisitor(context: context);
    DocumentNode(definitions: classDefinitions).accept(visitor);

    return QueryDefinition(
      name: name,
      operationName: operationName,
      document: DocumentNode(
        definitions: gql.definitionsToSend(
          definitions,
          schemaService.schema,
          schemaService.typeVisitor,
        ),
      ),
      classes: [
        // Include enum definitions if convertEnumToString is false
        if (!schemaMap.convertEnumToString)
          ...context.usedEnums
              .map((e) => canonicalVisitor.enums[e.name]?.call())
              .whereType<Definition>(),
        ...visitor.context.generatedClasses,
        ...context.usedInputObjects
            .map((e) => canonicalVisitor.inputObjects[e.name]?.call())
            .whereType<Definition>(),
      ],
      inputs: visitor.context.inputsClasses,
      generateHelpers: options.generateHelpers,
      generateQueries: options.generateQueries,
      suffix: suffix,
    );
  }

  /// Determines the root type name and suffix for an operation.
  (String, String) _determineRootTypeAndSuffix(
    OperationDefinitionNode operation,
  ) {
    String suffix;
    switch (operation.type) {
      case OperationType.subscription:
        suffix = 'Subscription';
      case OperationType.mutation:
        suffix = 'Mutation';
      case OperationType.query:
        suffix = 'Query';
    }

    return (
      gql.rootTypeName(schemaService.schema, operation.type),
      suffix,
    );
  }

  /// Finds the parent type definition for a root type name.
  ObjectTypeDefinitionNode _findParentType(String rootTypeName) {
    // Runs for every operation, so it must not walk into the types.
    final parentType = schemaService.schema.definitions
        .whereType<ObjectTypeDefinitionNode>()
        .firstWhereOrNull((type) => type.name.value == rootTypeName);
    if (parentType == null) {
      throw MissingRootTypeException(rootTypeName);
    }

    return parentType;
  }

  /// Validates and merges duplicate classes, throwing an exception if conflicts exist.
  void _validateAndMergeDuplicateClasses(List<Definition> allClasses) {
    allClasses.mergeDuplicatesBy((a) => a.name, (a, b) {
      if (a.name == b.name && a != b) {
        throw DuplicatedClassesException(a, b);
      }
      return a;
    });
  }
}

/// Exception thrown when the generation process encounters an error.
class GenerationProcessError extends Error {
  GenerationProcessError(
    this.message, {
    this.context,
    this.suggestion,
  });

  final String message;
  final String? context;
  final String? suggestion;

  @override
  String toString() {
    final buffer = StringBuffer('GenerationProcessError: $message');
    if (context != null) {
      buffer.write('\nContext: $context');
    }
    if (suggestion != null) {
      buffer.write('\nSuggestion: $suggestion');
    }
    return buffer.toString();
  }
}
