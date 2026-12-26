import 'package:collection/collection.dart' show IterableExtension;
import 'package:dartpollo_annotation/schema/schema_options.dart';
import 'package:dartpollo_generator/generator/errors.dart';
import 'package:dartpollo_generator/visitor/type_definition_node_visitor.dart';
import 'package:gql/ast.dart';

import 'data/data.dart';

/// The definitions of all [documents] as one schema, in the order of the file
/// paths. The first definition of a type counts.
DocumentNode mergeSchemas(List<DocumentNode> documents) {
  if (documents.length == 1) return documents.single;
  // A document has no span of its own.
  String pathOf(DocumentNode document) =>
      '${document.definitions.whereType<TypeDefinitionNode>().firstOrNull?.name.span?.sourceUrl}';

  final names = <String>{};
  return DocumentNode(
    definitions: [
      for (final document in documents.sortedBy(pathOf))
        for (final definition in document.definitions)
          if (switch (definition) {
            TypeDefinitionNode(:final name) => names.add(name.value),
            SchemaDefinitionNode() => names.add('schema {'),
            _ => true,
          })
            definition,
    ],
  );
}

/// The name of the type in [schema] that holds the operations of [type].
String rootTypeName(DocumentNode schema, OperationType type) =>
    _declaredRootType(schema, type) ??
    switch (type) {
      OperationType.query => 'Query',
      OperationType.mutation => 'Mutation',
      OperationType.subscription => 'Subscription',
    };

/// The name of the root type of subscriptions in [schema], or null when its
/// `schema` definition has none. `Subscription` is an ordinary type then.
String? subscriptionTypeName(DocumentNode schema) =>
    _declaredRootType(schema, OperationType.subscription) ??
    (schema.definitions.any((d) => d is SchemaDefinitionNode)
        ? null
        : 'Subscription');

String? _declaredRootType(DocumentNode schema, OperationType type) => schema
    .definitions
    .expand(
      (definition) => switch (definition) {
        SchemaDefinitionNode(:final operationTypes) ||
        SchemaExtensionNode(:final operationTypes) => operationTypes,
        _ => const <OperationTypeDefinitionNode>[],
      },
    )
    .lastWhereOrNull((e) => e.operation == type)
    ?.type
    .name
    .value;

/// Get a full [TypeDefinitionNode] from a type node.
TypeDefinitionNode getTypeByName(
  TypeDefinitionNodeVisitor typeDefinitionNodeVisitor,
  TypeNode typeNode,
) {
  if (typeNode is ListTypeNode) {
    return getTypeByName(typeDefinitionNodeVisitor, typeNode.type);
  }

  final name = (typeNode as NamedTypeNode).name.value;

  final type = typeDefinitionNodeVisitor.getByName(name);

  if (type == null) {
    throw Exception('''Type $name was not found in schema.
Make sure your query is correct and your schema is updated.''');
  }

  return type;
}

/// [type] without its outer `!`.
TypeNode nullableType(TypeNode type) => switch (type) {
  NamedTypeNode() => NamedTypeNode(name: type.name),
  ListTypeNode() => ListTypeNode(type: type.type, isNonNull: false),
  _ => type,
};

/// Throws when [type] is only for results, but [place] is an input.
void checkInputType(TypeDefinitionNode type, String place) {
  if (type is ObjectTypeDefinitionNode ||
      type is InterfaceTypeDefinitionNode ||
      type is UnionTypeDefinitionNode) {
    throw InvalidTypeUseException(
      '$place has the type "${type.name.value}", which is not an input type.\n'
      'Use a scalar, an enum or an input type.',
    );
  }
}

/// The name of the type of [field] on [type]. An unknown field gives an empty
/// name: the visitor reports it.
String fieldTypeName(
  TypeDefinitionNodeVisitor types,
  String type,
  FieldNode field,
) {
  final fields = switch (types.getByName(type)) {
    ObjectTypeDefinitionNode(:final fields) => fields,
    InterfaceTypeDefinitionNode(:final fields) => fields,
    _ => const <FieldDefinitionNode>[],
  };
  for (final definition in fields) {
    if (definition.name.value == field.name.value) {
      return getTypeByName(types, definition.type).name.value;
    }
  }
  return '';
}

/// [definitions] with a type condition on each inline fragment. `printNode` of
/// `package:gql` cannot print one without it.
List<DefinitionNode> definitionsToSend(
  List<DefinitionNode> definitions,
  DocumentNode schema,
  TypeDefinitionNodeVisitor types,
) => [
  for (final node in definitions)
    switch (node) {
      OperationDefinitionNode() => OperationDefinitionNode(
        type: node.type,
        name: node.name,
        variableDefinitions: node.variableDefinitions,
        directives: node.directives,
        span: node.span,
        selectionSet: _withTypeConditions(
          node.selectionSet,
          rootTypeName(schema, node.type),
          types,
        ),
      ),
      FragmentDefinitionNode() => FragmentDefinitionNode(
        name: node.name,
        typeCondition: node.typeCondition,
        directives: node.directives,
        span: node.span,
        selectionSet: _withTypeConditions(
          node.selectionSet,
          node.typeCondition.on.name.value,
          types,
        ),
      ),
      _ => node,
    },
];

SelectionSetNode _withTypeConditions(
  SelectionSetNode selectionSet,
  String type,
  TypeDefinitionNodeVisitor types,
) => SelectionSetNode(
  span: selectionSet.span,
  selections: [
    for (final node in selectionSet.selections)
      switch (node) {
        FieldNode(:final selectionSet?) => FieldNode(
          name: node.name,
          alias: node.alias,
          arguments: node.arguments,
          directives: node.directives,
          span: node.span,
          selectionSet: _withTypeConditions(
            selectionSet,
            fieldTypeName(types, type, node),
            types,
          ),
        ),
        InlineFragmentNode(:final typeCondition) => InlineFragmentNode(
          typeCondition:
              typeCondition ??
              // The type of an introspection field is not in the schema.
              (type.isEmpty
                  ? null
                  : TypeConditionNode(
                      on: NamedTypeNode(name: NameNode(value: type)),
                    )),
          directives: node.directives,
          span: node.span,
          selectionSet: _withTypeConditions(
            node.selectionSet,
            typeCondition?.on.name.value ?? type,
            types,
          ),
        ),
        _ => node,
      },
  ],
);

/// Build a string representing a Dart type, given a GraphQL type.
TypeName buildTypeName(
  Node node,
  GeneratorOptions options, {
  bool dartType = true,
  Name? replaceLeafWith,
  required TypeDefinitionNodeVisitor typeDefinitionNodeVisitor,
}) {
  if (node is NamedTypeNode) {
    final type = typeDefinitionNodeVisitor.getByName(node.name.value);

    if (type != null) {
      if (type is ScalarTypeDefinitionNode) {
        final scalar = getSingleScalarMap(options, node.name.value);
        final dartTypeValue = scalar?.dartType;
        final graphQLTypeValue = scalar?.graphQLType;

        if (dartType && dartTypeValue != null && dartTypeValue.name != null) {
          return DartTypeName(
            name: dartTypeValue.name!,
            isNonNull: node.isNonNull,
          );
        } else if (graphQLTypeValue != null) {
          return TypeName(
            name: graphQLTypeValue,
            isNonNull: node.isNonNull,
          );
        }
      }

      if (type is EnumTypeDefinitionNode ||
          type is InputObjectTypeDefinitionNode) {
        return TypeName(name: type.name.value, isNonNull: node.isNonNull);
      }

      return TypeName(
        name: replaceLeafWith?.name ?? type.name.value,
        isNonNull: node.isNonNull,
      );
    }

    return TypeName(name: node.name.value, isNonNull: node.isNonNull);
  }

  if (node is ListTypeNode) {
    final typeName = buildTypeName(
      node.type,
      options,
      dartType: dartType,
      replaceLeafWith: replaceLeafWith,
      typeDefinitionNodeVisitor: typeDefinitionNodeVisitor,
    );
    return ListOfTypeName(
      typeName: typeName,
      isNonNull: node.isNonNull,
    );
  }

  throw Exception('Unable to build type name');
}

Map<String, ScalarMap> _defaultScalarMapping = {
  'Boolean': ScalarMap(
    graphQLType: 'Boolean',
    dartType: const DartType(name: 'bool'),
  ),
  'Float': ScalarMap(
    graphQLType: 'Float',
    dartType: const DartType(name: 'double'),
  ),
  'ID': ScalarMap(
    graphQLType: 'ID',
    dartType: const DartType(name: 'String'),
  ),
  'UUID': ScalarMap(
    graphQLType: 'UUID',
    dartType: const DartType(name: 'String'),
  ),
  'JSONString': ScalarMap(
    graphQLType: 'JSONString',
    dartType: const DartType(name: 'String'),
  ),
  'Int': ScalarMap(
    graphQLType: 'Int',
    dartType: const DartType(name: 'int'),
  ),
  'GenericScalar': ScalarMap(
    graphQLType: 'GenericScalar',
    dartType: const DartType(name: 'Object'),
  ),
  'String': ScalarMap(
    graphQLType: 'String',
    dartType: const DartType(name: 'String'),
  ),
};

/// Retrieve a scalar mapping of a type.
ScalarMap? getSingleScalarMap(
  GeneratorOptions options,
  String type, {
  bool throwOnNotFound = true,
}) {
  final scalarMap = options.scalarMapping
      .followedBy(_defaultScalarMapping.values)
      .firstWhere(
        (m) => m!.graphQLType == type,
        orElse: () => null,
      );

  if (throwOnNotFound && scalarMap == null) {
    throw MissingScalarConfigurationException(type);
  }

  return scalarMap;
}

/// Retrieve imports of a scalar map.
Iterable<String> importsOfScalar(GeneratorOptions options, String type) {
  final scalarMapping = options.scalarMapping.firstWhere(
    (m) => m!.graphQLType == type,
    orElse: () => null,
  );

  final customParserImport = scalarMapping?.customParserImport;

  final result = List<String>.from(scalarMapping?.dartType?.imports ?? []);

  if (customParserImport != null) {
    result.add(customParserImport);
  }

  return result;
}
