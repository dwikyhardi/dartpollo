import 'package:collection/collection.dart' show IterableExtension;
import 'package:dartpollo_generator/generator.dart';
import 'package:dartpollo_generator/generator/class_generator.dart';
import 'package:dartpollo_generator/generator/data/data.dart';
import 'package:dartpollo_generator/generator/data/nullable.dart';
import 'package:dartpollo_generator/generator/enum_generator.dart';
import 'package:dartpollo_generator/generator/ephemeral_data.dart';
import 'package:dartpollo_generator/generator/errors.dart';
import 'package:dartpollo_generator/generator/graphql_helpers.dart' as gql;
import 'package:dartpollo_generator/generator/helpers.dart';
import 'package:dartpollo_generator/visitor/typed_fragment_expander.dart';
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
  final Set<FragmentName> _mixins = {};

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
      for (final fragment in node.selections.whereType<InlineFragmentNode>()) {
        final type = fragment.typeCondition!.on.name.value;
        final className = ClassName.fromPath(
          path: nextContext
              .withAlias(alias: ClassName(name: type))
              .fullPathName(),
        );
        final objects = fragment is SharedFragmentNode
            ? fragment.objectTypes
            : [type];
        for (final object in objects) {
          possibleTypes[object] = className;
        }
      }
    }

    final partOfUnion = nextContext.ofUnion != null;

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
        mixins: _mixins.toList(),
        extension: partOfUnion
            ? ClassName.fromPath(
                path: nextContext.rollbackPath().fullPathName(),
              )
            : null,
        factoryPossibilities: possibleTypes,
        typeNameField: ClassPropertyName(
          name: context.schemaMap.typeNameField,
        ),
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
      isOptional: node is OptionalFieldNode,
      onNewClassFound: (nextContext) {
        if (node.selectionSet?.selections.isEmpty ?? true) {
          throw InvalidTypeUseException(
            'The field "$fieldName" has the type '
            '"${nextContext.currentType!.name.value}", so it needs a selection.\n'
            'Write the fields that you want, as in "$fieldName { ... }".',
          );
        }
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
    // [TypedFragmentExpander] leaves only inline fragments on one of the object
    // types of a union or an interface, or one that several of them share.
    final typeCondition = node.typeCondition!.on;
    logFn(
      context,
      context.align + 1,
      '${context.path}: ... on ${typeCondition.name.value}',
    );
    final nextType = gql.getTypeByName(
      context.typeDefinitionNodeVisitor,
      typeCondition,
    );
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
    final type = hasDefault ? gql.nullableType(node.type) : node.type;

    final leafType = gql.getTypeByName(
      context.typeDefinitionNodeVisitor,
      type,
    );
    gql.checkInputType(
      leafType,
      'The variable "\$${node.variable.name.value}"',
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
        dartTypeName = EnumGenerator.stringType(dartTypeName);
      } else {
        jsonKeyAnnotation['unknownEnumValue'] =
            '${EnumName(name: dartTypeName.name).namePrintable}.${EnumGenerator.unknownEnumValue.name.namePrintable}';
      }
    } else if (leafType is InputObjectTypeDefinitionNode) {
      addUsedInputObjectsAndEnums(leafType);
    } else if (leafType is ScalarTypeDefinitionNode) {
      ClassGenerator.addCustomScalarParsers(
        fieldType: type,
        dartTypeName: dartTypeName,
        context: context,
        jsonKeyAnnotation: jsonKeyAnnotation,
      );
    }

    final inputName = QueryInputName(name: node.variable.name.value);

    if (inputName.namePrintable != inputName.name) {
      jsonKeyAnnotation['name'] = '\'${inputName.name}\'';
    }

    final annotations = <String>[];

    if (jsonKeyAnnotation.isNotEmpty) {
      annotations.add(ClassGenerator.jsonKeyString(jsonKeyAnnotation));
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
