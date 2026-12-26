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

  /// The interfaces that `extend` adds to a type, and the types that it adds to
  /// a union, by the name of the extended type.
  final Map<String, Set<String>> extensions = {};

  void _extend(NameNode type, List<NamedTypeNode> added) =>
      (extensions[type.value] ??= {}).addAll(added.map((e) => e.name.value));

  @override
  void visitObjectTypeExtensionNode(ObjectTypeExtensionNode node) {
    _extend(node.name, node.interfaces);
    super.visitObjectTypeExtensionNode(node);
  }

  @override
  void visitInterfaceTypeExtensionNode(InterfaceTypeExtensionNode node) {
    _extend(node.name, node.interfaces);
    super.visitInterfaceTypeExtensionNode(node);
  }

  @override
  void visitUnionTypeExtensionNode(UnionTypeExtensionNode node) {
    _extend(node.name, node.types);
    super.visitUnionTypeExtensionNode(node);
  }

  /// Gets type definition node by type name
  TypeDefinitionNode? getByName(String name) => types[name];
}
