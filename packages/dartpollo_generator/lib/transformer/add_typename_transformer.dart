import 'package:gql/ast.dart';

/// Adds the type name field to every selection set of an operation or
/// fragment, except the root of a subscription.
class AppendTypename extends TransformingVisitor {
  /// Adds [typeName] to every selection set, except those on the root type of
  /// subscriptions, [subscriptionType].
  AppendTypename(this.typeName, {this.subscriptionType = 'Subscription'});

  /// type name value
  final String typeName;

  /// The name of the root type of subscriptions in the schema, if it has one.
  final String? subscriptionType;

  /// appends type name to OperationDefinitionNode
  @override
  OperationDefinitionNode visitOperationDefinitionNode(
    OperationDefinitionNode node,
  ) => OperationDefinitionNode(
    type: node.type,
    name: node.name,
    variableDefinitions: node.variableDefinitions,
    directives: node.directives,
    span: node.span,
    selectionSet: _append(
      node.selectionSet,
      isSubscriptionRoot: node.type == OperationType.subscription,
    ),
  );

  /// appends type name to FragmentDefinitionNode
  @override
  FragmentDefinitionNode visitFragmentDefinitionNode(
    FragmentDefinitionNode node,
  ) => FragmentDefinitionNode(
    name: node.name,
    typeCondition: node.typeCondition,
    directives: node.directives,
    span: node.span,
    selectionSet: _append(
      node.selectionSet,
      isSubscriptionRoot: node.typeCondition.on.name.value == subscriptionType,
    ),
  );

  SelectionSetNode _append(
    SelectionSetNode node, {
    bool isSubscriptionRoot = false,
  }) {
    // GraphQL allows one root field in a subscription, and not this one.
    final append =
        !isSubscriptionRoot &&
        node.selections.isNotEmpty &&
        !node.selections.any(
          (s) => s is FieldNode && (s.alias ?? s.name).value == typeName,
        );

    return SelectionSetNode(
      span: node.span,
      selections: [
        for (final selection in node.selections)
          switch (selection) {
            FieldNode(:final selectionSet?) => FieldNode(
              name: selection.name,
              alias: selection.alias,
              arguments: selection.arguments,
              directives: selection.directives,
              span: selection.span,
              selectionSet: _append(selectionSet),
            ),
            InlineFragmentNode() => InlineFragmentNode(
              typeCondition: selection.typeCondition,
              directives: selection.directives,
              span: selection.span,
              selectionSet: _append(
                selection.selectionSet,
                isSubscriptionRoot: isSubscriptionRoot,
              ),
            ),
            _ => selection,
          },
        if (append) FieldNode(name: NameNode(value: typeName)),
      ],
    );
  }
}
