import 'package:gql/ast.dart';

List<MapEntry<String, TypeDefinitionNode>> _defaultScalars =
    ['Boolean', 'Float', 'ID', 'Int', 'String']
        .map(
          (e) => MapEntry(
            e,
            ScalarTypeDefinitionNode(
              name: NameNode(value: e),
            ),
          ),
        )
        .toList();

/// Visits all type definition nodes recursively
class TypeDefinitionNodeVisitor extends RecursiveVisitor {
  /// Stores all type definition nodes
  Map<String, TypeDefinitionNode> types = Map.fromEntries(_defaultScalars);

  @override
  void visitObjectTypeDefinitionNode(
    ObjectTypeDefinitionNode node,
  ) {
    types[node.name.value] = node;
    super.visitObjectTypeDefinitionNode(node);
  }

  @override
  void visitScalarTypeDefinitionNode(
    ScalarTypeDefinitionNode node,
  ) {
    types[node.name.value] = node;
    super.visitScalarTypeDefinitionNode(node);
  }

  @override
  void visitInterfaceTypeDefinitionNode(
    InterfaceTypeDefinitionNode node,
  ) {
    types[node.name.value] = node;
    super.visitInterfaceTypeDefinitionNode(node);
  }

  @override
  void visitUnionTypeDefinitionNode(
    UnionTypeDefinitionNode node,
  ) {
    types[node.name.value] = node;
    super.visitUnionTypeDefinitionNode(node);
  }

  @override
  void visitInputObjectTypeDefinitionNode(
    InputObjectTypeDefinitionNode node,
  ) {
    types[node.name.value] = node;
    super.visitInputObjectTypeDefinitionNode(node);
  }

  @override
  void visitEnumTypeDefinitionNode(
    EnumTypeDefinitionNode node,
  ) {
    types[node.name.value] = node;
    super.visitEnumTypeDefinitionNode(node);
  }

  /// Adds what `extend` adds to a type to the definition of the type.
  @override
  void visitDocumentNode(DocumentNode node) {
    super.visitDocumentNode(node);
    for (final extension in node.definitions.whereType<TypeExtensionNode>()) {
      final name = extension.name.value;
      final extended = switch ((types[name], extension)) {
        (
          final ObjectTypeDefinitionNode type,
          ObjectTypeExtensionNode(:final interfaces, :final fields),
        ) =>
          ObjectTypeDefinitionNode(
            name: type.name,
            description: type.description,
            directives: type.directives,
            interfaces: [...type.interfaces, ...interfaces],
            fields: [...type.fields, ...fields],
          ),
        (
          final InterfaceTypeDefinitionNode type,
          InterfaceTypeExtensionNode(:final interfaces, :final fields),
        ) =>
          InterfaceTypeDefinitionNode(
            name: type.name,
            description: type.description,
            directives: type.directives,
            interfaces: [...type.interfaces, ...interfaces],
            fields: [...type.fields, ...fields],
          ),
        (
          final UnionTypeDefinitionNode type,
          UnionTypeExtensionNode(types: final members),
        ) =>
          UnionTypeDefinitionNode(
            name: type.name,
            description: type.description,
            directives: type.directives,
            types: [...type.types, ...members],
          ),
        _ => null,
      };
      if (extended != null) types[name] = extended;
    }
  }

  /// Gets type definition node by type name
  TypeDefinitionNode? getByName(String name) => types[name];
}
