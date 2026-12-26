import 'package:dartpollo_annotation/schema/schema_options.dart';
import 'package:gql/ast.dart';

import '../generator/graphql_helpers.dart' as gql;
import '../visitor/type_definition_node_visitor.dart';

/// Service responsible for schema operations including parsing, validation,
/// and type lookup functionality.
///
/// This service provides a centralized interface for all schema-related operations
/// in the DartPollo code generation process. It handles:
/// - Schema parsing and type visitor initialization
/// - Type definition lookups by name
/// - Custom import extraction for scalar types
/// - Schema validation and consistency checks
///
/// The service is designed to be immutable after construction, with the schema
/// and type visitor being initialized once and reused throughout the generation process.
class SchemaService {
  /// Creates a new SchemaService and initializes the type visitor.
  ///
  /// The constructor automatically processes the schema by accepting the
  /// type visitor, which builds an internal index of all type definitions
  /// for efficient lookup operations.
  ///
  /// [schema] The GraphQL schema document to process
  SchemaService(this.schema) : typeVisitor = TypeDefinitionNodeVisitor() {
    schema.accept(typeVisitor);
  }

  /// The GraphQL schema document containing all type definitions
  final DocumentNode schema;

  /// Visitor that indexes all type definitions for fast lookup
  final TypeDefinitionNodeVisitor typeVisitor;

  /// Extracts custom imports required for scalar types based on generator options.
  ///
  /// This method analyzes all scalar types defined in the schema and determines
  /// which custom imports are needed based on the scalar mapping configuration
  /// in the generator options. It's used to generate the appropriate import
  /// statements in the generated Dart code.
  ///
  /// [options] The generator options containing scalar mapping configuration
  ///
  /// Returns a list of import statements needed for custom scalar types
  ///
  /// Example:
  /// ```dart
  /// final imports = schemaService.extractCustomImports(options);
  /// // imports might contain: ['package:my_app/scalars.dart']
  /// ```
  List<String> extractCustomImports(GeneratorOptions options) {
    return typeVisitor.types.values
        .whereType<ScalarTypeDefinitionNode>()
        .map((type) => gql.importsOfScalar(options, type.name.value))
        .expand((i) => i)
        .toSet()
        .toList();
  }
}
