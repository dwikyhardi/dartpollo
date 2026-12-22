import 'package:collection/collection.dart' show IterableExtension;
import 'package:dartpollo_generator/generator.dart';
import 'package:dartpollo_generator/generator/data/data.dart';
import 'package:dartpollo_generator/generator/data/nullable.dart';
import 'package:dartpollo_generator/generator/enum_generator.dart';
import 'package:dartpollo_generator/generator/ephemeral_data.dart';
import 'package:dartpollo_generator/generator/graphql_helpers.dart' as gql;
import 'package:dartpollo_generator/generator/helpers.dart';
import 'package:gql/ast.dart';

/// Visitor for types generation
class GeneratorVisitor extends RecursiveVisitor {
  /// Constructor
  GeneratorVisitor({
    required this.context,
  });

  /// Current context
  final Context context;

  /// Selection nodes
  SelectionSetNode? selectionSetNode;

  /// Class properties
  final List<ClassProperty> _classProperties = [];

  /// Mixnis
  final List<FragmentName> _mixins = [];

  @override
  void visitSelectionSetNode(SelectionSetNode node) {
    final nextContext = context.withAlias();

    logFn(context, nextContext.align, '-> Class');
    logFn(
      context,
      nextContext.align,
      '┌ ${nextContext.path}[${nextContext.currentType!.name.value}][${nextContext.currentClassName} ${nextContext.currentFieldName}] (${nextContext.alias ?? ''})',
    );
    super.visitSelectionSetNode(node);

    final possibleTypes = <String, Name>{};

    if (nextContext.currentType is UnionTypeDefinitionNode ||
        nextContext.currentType is InterfaceTypeDefinitionNode) {
      // Filter by requested types
      final keys = node.selections
          .whereType<InlineFragmentNode>()
          .map((n) => n.typeCondition?.on.name.value)
          .whereType<String>();

      final values = keys.map(
        (t) => ClassName.fromPath(
          path: nextContext.withAlias(alias: ClassName(name: t)).fullPathName(),
        ),
      );

      possibleTypes.addAll(Map.fromIterables(keys, values));
    }

    final partOfUnion = nextContext.ofUnion != null;
    if (partOfUnion) {}

    final name = ClassName.fromPath(path: nextContext.fullPathName());
    logFn(
      context,
      nextContext.align,
      '└ ${nextContext.path}[${nextContext.currentType!.name.value}][${nextContext.currentClassName} ${nextContext.currentFieldName}] (${nextContext.alias ?? ''})',
    );
    logFn(
      context,
      nextContext.align,
      '<- Generated class ${name.namePrintable}.',
    );

    nextContext.generatedClasses.add(
      ClassDefinition(
        name: name,
        properties: _classProperties,
        mixins: _mixins,
        extension: partOfUnion
            ? ClassName.fromPath(
                path: nextContext.rollbackPath().fullPathName(),
              )
            : null,
        factoryPossibilities: possibleTypes,
      ),
    );
  }

  @override
  void visitFieldNode(FieldNode node) {
    final fieldName = node.name.value;
    final name = node.alias?.value;

    final property = createClassProperty(
      fieldName: ClassPropertyName(name: fieldName),
      fieldAlias: name != null ? ClassPropertyName(name: name) : null,
      context: context,
      onNewClassFound: (nextContext) {
        node.visitChildren(
          GeneratorVisitor(
            context: nextContext,
          ),
        );
      },
    );
    _classProperties.add(property);
  }

  @override
  void visitInlineFragmentNode(InlineFragmentNode node) {
    logFn(
      context,
      context.align + 1,
      '${context.path}: ... on ${node.typeCondition!.on.name.value}',
    );
    final nextType = gql.getTypeByName(
      context.typeDefinitionNodeVisitor,
      node.typeCondition!.on,
    );

    if (nextType.name.value == context.currentType!.name.value) {
      final visitor = GeneratorVisitor(
        context: context.nextTypeWithSamePath(
          nextType: nextType,
          nextClassName: null,
          nextFieldName: null,
          ofUnion: Nullable<TypeDefinitionNode?>(context.currentType),
          inputsClasses: [],
          fragments: [],
        ),
      );
      node.selectionSet.visitChildren(visitor);
    } else {
      final visitor = GeneratorVisitor(
        context: context.next(
          nextType: nextType,
          nextClassName: ClassName(name: nextType.name.value),
          nextFieldName: ClassPropertyName(name: nextType.name.value),
          ofUnion: Nullable<TypeDefinitionNode?>(context.currentType),
          inputsClasses: [],
          fragments: [],
        ),
      );
      node.visitChildren(visitor);
    }
  }

  ///
  void addUsedInputObjectsAndEnums(InputObjectTypeDefinitionNode node) {
    if (context.usedInputObjects.contains(ClassName(name: node.name.value))) {
      return;
    }
    context.usedInputObjects.add(ClassName(name: node.name.value));

    for (final field in node.fields) {
      final type = gql.getTypeByName(
        context.typeDefinitionNodeVisitor,
        field.type,
      );

      if (type is InputObjectTypeDefinitionNode) {
        addUsedInputObjectsAndEnums(type);
      } else if (type is EnumTypeDefinitionNode) {
        context.usedEnums.add(EnumName(name: type.name.value));
      }
    }
  }

  @override
  void visitVariableDefinitionNode(VariableDefinitionNode node) {
    // Per the GraphQL spec, a variable with a default value may be left out,
    // even when its type is non-null. A default of null changes nothing.
    final defaultValue = node.defaultValue?.value;
    final hasDefault = defaultValue != null && defaultValue is! NullValueNode;
    final type = hasDefault ? _nullable(node.type) : node.type;

    final leafType = gql.getTypeByName(
      context.typeDefinitionNodeVisitor,
      type,
    );

    final nextClassName = context
        .nextTypeWithNoPath(
          nextType: leafType,
          nextClassName: ClassName(name: leafType.name.value),
          nextFieldName: ClassName(name: node.variable.name.value),
          ofUnion: Nullable<TypeDefinitionNode?>(null),
        )
        .fullPathName();

    var dartTypeName = gql.buildTypeName(
      type,
      context.options,
      replaceLeafWith: ClassName.fromPath(path: nextClassName),
      typeDefinitionNodeVisitor: context.typeDefinitionNodeVisitor,
    );

    final jsonKeyAnnotation = <String, String>{
      // Leave out an unset variable, so the server uses the default instead
      // of null. Null is not even a value of a non-null variable.
      if (hasDefault) 'includeIfNull': 'false',
    };

    if (leafType is EnumTypeDefinitionNode) {
      context.usedEnums.add(EnumName(name: leafType.name.value));

      // Check if convertEnumToString is enabled
      if (context.schemaMap.convertEnumToString) {
        // Convert enum to String
        if (type is ListTypeNode) {
          // For lists of enums, modify the type to be List<String>
          dartTypeName = ListOfTypeName(
            typeName: TypeName(name: 'String'),
            isNonNull: dartTypeName.isNonNull,
          );
        } else {
          // For single enums, use String
          dartTypeName = TypeName(
            name: 'String',
            isNonNull: dartTypeName.isNonNull,
          );
        }
      } else {
        // Original behavior when convertEnumToString is false
        final variableNodeType = type;
        if (variableNodeType is ListTypeNode) {
          final innerDartTypeName = gql.buildTypeName(
            variableNodeType.type,
            context.options,
            replaceLeafWith: ClassName.fromPath(path: nextClassName),
            typeDefinitionNodeVisitor: context.typeDefinitionNodeVisitor,
          );
          jsonKeyAnnotation['unknownEnumValue'] =
              '${EnumName(name: innerDartTypeName.name).dartTypeSafe}.${EnumGenerator.unknownEnumValue.name.namePrintable}';
        } else {
          jsonKeyAnnotation['unknownEnumValue'] =
              '${EnumName(name: dartTypeName.name).dartTypeSafe}.${EnumGenerator.unknownEnumValue.name.namePrintable}';
        }
      }
    } else if (leafType is InputObjectTypeDefinitionNode) {
      addUsedInputObjectsAndEnums(leafType);
    } else if (leafType is ScalarTypeDefinitionNode) {
      final scalar = gql.getSingleScalarMap(
        context.options,
        leafType.name.value,
      );

      if (scalar?.customParserImport != null &&
          leafType.name.value == scalar?.graphQLType) {
        final graphqlTypeName = gql.buildTypeName(
          type,
          context.options,
          dartType: false,
          typeDefinitionNodeVisitor: context.typeDefinitionNodeVisitor,
        );

        jsonKeyAnnotation['fromJson'] =
            'fromGraphQL${graphqlTypeName.parserSafe}ToDart${dartTypeName.parserSafe}';
        jsonKeyAnnotation['toJson'] =
            'fromDart${dartTypeName.parserSafe}ToGraphQL${graphqlTypeName.parserSafe}';
      }
    }

    final inputName = QueryInputName(name: node.variable.name.value);

    if (inputName.namePrintable != inputName.name) {
      jsonKeyAnnotation['name'] = '\'${inputName.name}\'';
    }

    final annotations = <String>[];

    if (jsonKeyAnnotation.isNotEmpty) {
      // Create the JSON key annotation string with consistent ordering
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
      final jsonKey = orderedEntries.join(', ');
      annotations.add('JsonKey($jsonKey)');
    }

    context.inputsClasses.add(
      QueryInput(
        type: dartTypeName,
        name: inputName,
        annotations: annotations,
      ),
    );
  }

  @override
  void visitFragmentSpreadNode(FragmentSpreadNode node) {
    logFn(
      context,
      context.align + 1,
      '${context.path}: ... expanding ${node.name.value}',
    );
    final fragmentName = FragmentName.fromPath(
      path: context
          .sameTypeWithNoPath(
            alias: FragmentName(name: node.name.value),
            ofUnion: Nullable<TypeDefinitionNode?>(null),
          )
          .fullPathName(),
    );

    final visitor = GeneratorVisitor(
      context: context.sameTypeWithNextPath(
        alias: fragmentName,
        generatedClasses: [],
        ofUnion: Nullable<TypeDefinitionNode?>(null),
        log: false,
      ),
    );
    final fragmentDef = context.fragments.firstWhereOrNull(
      (fragment) => fragment.name.value == node.name.value,
    );
    fragmentDef?.visitChildren(visitor);

    _mixins
      ..add(fragmentName)
      ..addAll(visitor._mixins);
  }

  @override
  void visitFragmentDefinitionNode(FragmentDefinitionNode node) {
    final partName = FragmentName(name: node.name.value);
    final nextContext = context.sameTypeWithNoPath(
      alias: partName,
      ofUnion: Nullable<TypeDefinitionNode?>(null),
    );

    logFn(context, nextContext.align, '-> Fragment');
    logFn(
      context,
      nextContext.align,
      '┌ ${nextContext.path}[${node.name.value}]',
    );
    nextContext.fragments.add(node);

    final nextType = gql.getTypeByName(
      nextContext.typeDefinitionNodeVisitor,
      node.typeCondition.on,
    );

    final visitorContext = Context(
      schema: context.schema,
      typeDefinitionNodeVisitor: context.typeDefinitionNodeVisitor,
      options: context.options,
      schemaMap: context.schemaMap,
      path: [nextContext.alias].whereType<Name>().toList(),
      currentType: nextType,
      currentFieldName: null,
      currentClassName: null,
      alias: nextContext.alias,
      generatedClasses: nextContext.generatedClasses,
      inputsClasses: [],
      fragments: [],
      usedEnums: nextContext.usedEnums,
      usedInputObjects: nextContext.usedInputObjects,
    );

    final visitor = GeneratorVisitor(context: visitorContext);

    node.selectionSet.visitChildren(visitor);

    final otherMixinsProps = nextContext.generatedClasses
        .whereType<FragmentClassDefinition>()
        .where((def) => visitor._mixins.contains(def.name))
        .map((def) => def.properties)
        .expand((a) => a)
        .mergeDuplicatesBy((a) => a.name, (a, b) => a);

    final fragmentName = FragmentName.fromPath(
      path: nextContext.fullPathName(),
    );
    logFn(
      context,
      nextContext.align,
      '└ ${nextContext.path}[${node.name.value}]',
    );
    logFn(
      context,
      nextContext.align,
      '<- Generated fragment ${fragmentName.namePrintable}.',
    );

    nextContext.generatedClasses.add(
      FragmentClassDefinition(
        name: fragmentName,
        properties: visitor._classProperties
            .followedBy(otherMixinsProps)
            .toList(),
      ),
    );
  }
}

TypeNode _nullable(TypeNode type) => switch (type) {
  NamedTypeNode() => NamedTypeNode(name: type.name),
  ListTypeNode() => ListTypeNode(type: type.type, isNonNull: false),
  _ => type,
};
