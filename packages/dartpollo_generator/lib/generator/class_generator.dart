import 'package:dartpollo_generator/generator/data/data.dart';
import 'package:dartpollo_generator/generator/data/nullable.dart';
import 'package:dartpollo_generator/generator/enum_generator.dart';
import 'package:dartpollo_generator/generator/ephemeral_data.dart';
import 'package:dartpollo_generator/generator/graphql_helpers.dart' as gql;
import 'package:dartpollo_generator/generator/helpers.dart';
import 'package:gql/ast.dart';

/// Generator for GraphQL class definitions
class ClassGenerator {
  const ClassGenerator._();

  /// Core method to create a class property (extracted from main generator)
  static ClassProperty createClassProperty({
    required ClassPropertyName fieldName,
    ClassPropertyName? fieldAlias,
    required TypeNode fieldType,
    List<DirectiveNode>? fieldDirectives,
    required Context context,
    required void Function(Context) onNewClassFound,
  }) {
    final nextType = gql.getTypeByName(
      context.typeDefinitionNodeVisitor,
      fieldType,
    );

    final aliasedContext = context.withAlias(
      nextFieldName: fieldName,
      nextClassName: ClassName(name: nextType.name.value),
      alias: fieldAlias,
    );

    final nextClassName = aliasedContext.fullPathName();

    final dartTypeName = gql.buildTypeName(
      fieldType,
      context.options,
      replaceLeafWith: ClassName.fromPath(path: nextClassName),
      typeDefinitionNodeVisitor: context.typeDefinitionNodeVisitor,
    );

    logFn(
      context,
      aliasedContext.align + 1,
      '${aliasedContext.path}[${aliasedContext.currentType!.name.value}][${aliasedContext.currentClassName} ${aliasedContext.currentFieldName}] ${fieldAlias == null ? '' : '($fieldAlias) '}-> ${dartTypeName.namePrintable}',
    );

    // Handle complex types that need class generation
    if (nextType is ObjectTypeDefinitionNode ||
        nextType is UnionTypeDefinitionNode ||
        nextType is InterfaceTypeDefinitionNode) {
      onNewClassFound(
        aliasedContext.next(
          nextType: nextType,
          nextFieldName: fieldName,
          nextClassName: ClassName(name: nextType.name.value),
          alias: fieldAlias,
          ofUnion: Nullable<TypeDefinitionNode?>(null),
        ),
      );
    }

    final name = fieldAlias ?? fieldName;

    // Handle annotations
    final jsonKeyAnnotation = <String, String>{};
    if (name.namePrintable != name.name) {
      jsonKeyAnnotation['name'] = '\'${name.name}\'';
    }

    // Handle custom scalars
    if (nextType is ScalarTypeDefinitionNode) {
      addCustomScalarParsers(
        fieldType: fieldType,
        dartTypeName: dartTypeName,
        context: context,
        jsonKeyAnnotation: jsonKeyAnnotation,
      );
    }
    // Handle enums
    else if (nextType is EnumTypeDefinitionNode) {
      context.usedEnums.add(EnumName(name: nextType.name.value));

      if (context.schemaMap.convertEnumToString) {
        // If convertEnumToString is enabled, we'll return a String instead of an enum
        return EnumGenerator.handleEnumToStringConversion(
          fieldType: fieldType,
          dartTypeName: dartTypeName,
          name: name,
          fieldDirectives: fieldDirectives,
        );
      } else {
        // Original behavior when convertEnumToString is false
        EnumGenerator.addUnknownEnumValueAnnotation(
          fieldType: fieldType,
          dartTypeName: dartTypeName,
          jsonKeyAnnotation: jsonKeyAnnotation,
        );
      }
    }

    final annotations = <String>[];

    if (jsonKeyAnnotation.isNotEmpty) {
      annotations.add(jsonKeyString(jsonKeyAnnotation));
    }
    annotations.addAll(proceedDeprecated(fieldDirectives));

    return ClassProperty(
      type: dartTypeName,
      name: name,
      annotations: annotations,
    );
  }

  /// Adds the custom scalar parsers of [fieldType] to [jsonKeyAnnotation].
  static void addCustomScalarParsers({
    required TypeNode fieldType,
    required TypeName dartTypeName,
    required Context context,
    required Map<String, String> jsonKeyAnnotation,
  }) {
    final type = gql.getTypeByName(
      context.typeDefinitionNodeVisitor,
      fieldType,
    );
    final scalar = gql.getSingleScalarMap(context.options, type.name.value);
    if (scalar?.customParserImport == null) return;

    final graphqlTypeName = gql.buildTypeName(
      fieldType,
      context.options,
      dartType: false,
      typeDefinitionNodeVisitor: context.typeDefinitionNodeVisitor,
    );

    jsonKeyAnnotation['fromJson'] =
        'fromGraphQL${graphqlTypeName.parserSafe}ToDart${dartTypeName.parserSafe}';
    jsonKeyAnnotation['toJson'] =
        'fromDart${dartTypeName.parserSafe}ToGraphQL${graphqlTypeName.parserSafe}';
  }

  /// The `JsonKey` annotation, with consistent ordering.
  static String jsonKeyString(Map<String, String> jsonKeyAnnotation) {
    final orderedEntries = <String>[];
    if (jsonKeyAnnotation.containsKey('name')) {
      orderedEntries.add('name: ${jsonKeyAnnotation['name']}');
    }
    if (jsonKeyAnnotation.containsKey('unknownEnumValue')) {
      orderedEntries.add(
        'unknownEnumValue: ${jsonKeyAnnotation['unknownEnumValue']}',
      );
    }
    // Add any other entries
    for (final entry in jsonKeyAnnotation.entries) {
      if (entry.key != 'name' && entry.key != 'unknownEnumValue') {
        orderedEntries.add('${entry.key}: ${entry.value}');
      }
    }
    return 'JsonKey(${orderedEntries.join(', ')})';
  }
}
