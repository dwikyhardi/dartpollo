import 'package:collection/collection.dart' show IterableExtension;
import 'package:dartpollo_annotation/schema/schema_options.dart';
import 'package:dartpollo_generator/generator/class_generator.dart';
import 'package:dartpollo_generator/generator/data/data.dart';
import 'package:dartpollo_generator/generator/errors.dart'
    show DuplicatedClassesException, MissingRootTypeException;
import 'package:dartpollo_generator/generator/graphql_helpers.dart'
    show nullableType;
import 'package:dartpollo_generator/services/generation_service.dart';
import 'package:dartpollo_generator/services/schema_service.dart';
import 'package:gql/ast.dart';

import 'generator/ephemeral_data.dart';

/// Callback function type for handling new class discoveries during generation.
///
/// This callback is invoked whenever a new class needs to be generated
/// during the GraphQL code generation process.
typedef OnNewClassFoundCallback = void Function(Context context);

/// Generates a complete library definition from GraphQL documents and schema.
///
/// This is the main entry point for generating Dart code from GraphQL documents.
/// It coordinates the entire generation process by:
/// 1. Creating necessary services (SchemaService, GenerationService)
/// 2. Delegating the generation work to the GenerationService
/// 3. Returning a complete LibraryDefinition with all generated code
///
/// **Parameters:**
/// - [path] - The file path for the generated library (used for naming)
/// - [gqlDocs] - List of GraphQL documents containing queries, mutations, subscriptions
/// - [options] - Generator configuration options (naming schemes, features, etc.)
/// - [schemaMap] - Schema mapping configuration for type resolution
/// - [fragmentsCommon] - Common fragments shared across documents
/// - [schema] - The GraphQL schema document
///
/// **Returns:**
/// A [LibraryDefinition] containing all generated classes, queries, and metadata
///
/// **Throws:**
/// - [GenerationProcessError] if generation fails
/// - [DuplicatedClassesException] if duplicate classes are detected
/// - [MissingRootTypeException] if required root types are missing
///
/// **Example:**
/// ```dart
/// final library = generateLibrary(
///   'lib/graphql/queries.dart',
///   [queryDocument, mutationDocument],
///   GeneratorOptions(),
///   SchemaMap(),
///   [],
///   schemaDocument,
/// );
/// ```
LibraryDefinition generateLibrary(
  String path,
  List<DocumentNode> gqlDocs,
  GeneratorOptions options,
  SchemaMap schemaMap,
  List<FragmentDefinitionNode> fragmentsCommon,
  DocumentNode schema,
) {
  // Create services with dependency injection
  final schemaService = SchemaService(schema);
  final generationService = GenerationService(
    schemaService: schemaService,
  );

  // Use GenerationService to generate the library
  return generationService.generateLibrary(
    path,
    gqlDocs,
    options,
    schemaMap,
    fragmentsCommon,
  );
}

/// Creates a class property object from GraphQL field information.
///
/// This function analyzes a GraphQL field and creates the corresponding
/// Dart class property with proper type mapping, annotations, and validation.
/// It delegates to [ClassGenerator].
///
/// **Parameters:**
/// - [fieldName] - The name of the field to create a property for
/// - [fieldAlias] - Optional alias for the field (used in queries)
/// - [context] - The current generation context containing schema and type information
/// - [onNewClassFound] - Optional callback for when new classes need to be generated
/// - [isOptional] - Whether the server can leave out the field, so that its
///   property is nullable for a non-null type too
///
/// **Returns:**
/// A [ClassProperty] object representing the Dart property
///
/// **Throws:**
/// - [Exception] if the field is not found in the GraphQL type
/// - [Exception] if unable to determine the field type
///
/// **Special Handling:**
/// - `__typename` fields are automatically handled with proper JSON annotations
/// - Regular object fields are processed using [ClassGenerator]
///
/// **Example:**
/// ```dart
/// final property = createClassProperty(
///   fieldName: ClassPropertyName(name: 'userId'),
///   context: generationContext,
///   onNewClassFound: (context) => print('New class: ${context.currentClassName}'),
/// );
/// ```
ClassProperty createClassProperty({
  required ClassPropertyName fieldName,
  ClassPropertyName? fieldAlias,
  required Context context,
  OnNewClassFoundCallback? onNewClassFound,
  bool isOptional = false,
}) {
  // Handle __typename field
  if (fieldName.name == context.schemaMap.typeNameField) {
    // The server answers under the alias.
    final name = fieldAlias ?? fieldName;
    return ClassProperty(
      type: TypeName(name: 'String'),
      name: name,
      annotations: [
        if (fieldAlias == null || name.namePrintable != name.name)
          "JsonKey(name: '${name.name}')",
      ],
      isResolveType: true,
    );
  }

  // Determine field type and directives based on current type
  var finalFields = <Node>[];
  if (context.currentType is ObjectTypeDefinitionNode) {
    finalFields = (context.currentType! as ObjectTypeDefinitionNode).fields;
  } else if (context.currentType is InterfaceTypeDefinitionNode) {
    finalFields = (context.currentType! as InterfaceTypeDefinitionNode).fields;
  }

  final regularField = finalFields
      .whereType<FieldDefinitionNode>()
      .firstWhereOrNull((f) => f.name.value == fieldName.name);

  final fieldType = regularField?.type;
  final fieldDirectives = regularField?.directives;

  if (fieldType == null) {
    throw Exception(
      '''Field $fieldName was not found in GraphQL type ${context.currentType?.name.value}.
Make sure your query is correct and your schema is updated.''',
    );
  }

  // Use ClassGenerator for regular object fields
  return ClassGenerator.createClassProperty(
    fieldName: fieldName,
    fieldAlias: fieldAlias,
    fieldType: isOptional ? nullableType(fieldType) : fieldType,
    fieldDirectives: fieldDirectives,
    context: context,
    onNewClassFound: onNewClassFound ?? (_) {},
  );
}
