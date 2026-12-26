import 'package:dartpollo_generator/generator/graphql_helpers.dart' as gql;
import 'package:dartpollo_generator/visitor/type_definition_node_visitor.dart';
import 'package:gql/ast.dart';

/// What a named fragment selects for every type it is on, and its inline
/// fragments on other types.
typedef _Parts = ({
  List<SelectionNode> common,
  List<InlineFragmentNode> typed,
  bool isChanged,
});

/// Moves the inline fragments of named fragments to the places that spread
/// them.
///
/// A named fragment becomes a mixin, and a mixin cannot have a class for each
/// possible type. The class of the field that spreads it can. The result is
/// only for the generation of classes, the document to send stays as it is.
class TypedFragmentExpander {
  /// Prepares the fragments in [definitions].
  TypedFragmentExpander(this._types, this._definitions)
    : _fragments = {
        for (final fragment
            in _definitions
                .whereType<FragmentDefinitionNode>()
                .toList()
                .reversed)
          fragment.name.value: fragment,
      };

  final TypeDefinitionNodeVisitor _types;
  final List<DefinitionNode> _definitions;
  final Map<String, FragmentDefinitionNode> _fragments;
  final Map<String, _Parts> _parts = {};

  /// The definitions with the inline fragments moved, or the same list when
  /// no fragment has one to move. [rootType] is the type of the operations.
  List<DefinitionNode> expand(String rootType) {
    if (!_fragments.keys.any((name) => _partsOf(name).isChanged)) {
      return _definitions;
    }
    return [
      for (final definition in _definitions)
        if (definition is OperationDefinitionNode)
          OperationDefinitionNode(
            type: definition.type,
            name: definition.name,
            variableDefinitions: definition.variableDefinitions,
            directives: definition.directives,
            selectionSet: _expand(definition.selectionSet.selections, rootType),
          )
        else if (definition is FragmentDefinitionNode)
          ?_expandFragment(definition)
        else
          definition,
    ];
  }

  FragmentDefinitionNode? _expandFragment(FragmentDefinitionNode node) {
    final parts = _partsOf(node.name.value);
    final type = node.typeCondition.on.name.value;
    if (parts.isChanged && parts.common.isEmpty) return null;
    return FragmentDefinitionNode(
      name: node.name,
      typeCondition: node.typeCondition,
      directives: node.directives,
      selectionSet: SelectionSetNode(
        selections: parts.isChanged
            ? _merge(parts.common, type)
            : _expandEach(node.selectionSet.selections, type),
      ),
    );
  }

  _Parts _partsOf(String name) => _parts[name] ??= () {
    final common = <SelectionNode>[];
    final typed = <InlineFragmentNode>[];
    final fragment = _fragments[name];
    if (fragment == null) {
      return (common: common, typed: typed, isChanged: false);
    }
    final type = fragment.typeCondition.on.name.value;
    final selections = fragment.selectionSet.selections;
    _split(selections, type, common, typed);
    return (
      common: common,
      typed: typed,
      isChanged: typed.isNotEmpty || _hasOtherType(selections, type),
    );
  }();

  bool _hasOtherType(List<SelectionNode> selections, String type) =>
      selections.whereType<InlineFragmentNode>().any(
        (node) =>
            (node.typeCondition?.on.name.value ?? type) != type ||
            _hasOtherType(node.selectionSet.selections, type),
      );

  /// Puts what applies to every object of [type] in [common], and the inline
  /// fragments that apply to some of them in [typed].
  void _split(
    Iterable<SelectionNode> selections,
    String type,
    List<SelectionNode> common,
    List<InlineFragmentNode> typed,
  ) {
    for (final node in selections) {
      if (node is InlineFragmentNode) {
        final condition = node.typeCondition?.on;
        if (condition == null ||
            condition.name.value == type ||
            _isObject(type) && _objectTypes(condition).contains(type)) {
          _split(node.selectionSet.selections, type, common, typed);
        } else {
          typed.add(node);
        }
      } else if (node is FragmentSpreadNode) {
        final parts = _partsOf(node.name.value);
        if (!parts.isChanged || parts.common.isNotEmpty) common.add(node);
        _split(parts.typed, type, common, typed);
      } else {
        common.add(node);
      }
    }
  }

  SelectionSetNode _expand(
    List<SelectionNode> selections,
    String type, {
    bool isMerged = false,
  }) {
    final hasTyped = selections.whereType<FragmentSpreadNode>().any(
      (node) => _partsOf(node.name.value).typed.isNotEmpty,
    );
    if (type.isEmpty || !hasTyped && !isMerged) {
      return SelectionSetNode(selections: _expandEach(selections, type));
    }

    final common = <SelectionNode>[];
    final typed = <InlineFragmentNode>[];
    _split(selections, type, common, typed);
    final typesOf = {
      for (final node in typed) node: _objectTypes(node.typeCondition!.on),
    };
    final possible = _isObject(type)
        ? const <String>{}
        : _objectTypes(NamedTypeNode(name: NameNode(value: type)));
    return SelectionSetNode(
      selections: [
        ..._merge(common, type),
        for (final object in possible)
          if (typed.any((node) => typesOf[node]!.contains(object)))
            InlineFragmentNode(
              typeCondition: TypeConditionNode(
                on: NamedTypeNode(name: NameNode(value: object)),
              ),
              selectionSet: _expand(
                typed.where((node) => typesOf[node]!.contains(object)).toList(),
                object,
                isMerged: true,
              ),
            ),
      ],
    );
  }

  List<SelectionNode> _expandEach(
    List<SelectionNode> selections,
    String type,
  ) => [
    for (final node in selections)
      switch (node) {
        FieldNode(:final selectionSet?) => _field(
          node,
          _expand(selectionSet.selections, _fieldType(type, node)),
        ),
        InlineFragmentNode() => InlineFragmentNode(
          typeCondition: node.typeCondition,
          directives: node.directives,
          selectionSet: _expand(
            node.selectionSet.selections,
            node.typeCondition?.on.name.value ?? type,
          ),
        ),
        _ => node,
      },
  ];

  /// [common] with one field for each response name.
  List<SelectionNode> _merge(List<SelectionNode> common, String type) {
    final groups = <String, List<SelectionNode>>{};
    for (final node in common) {
      final key = node is FieldNode
          ? (node.alias ?? node.name).value
          : '...${(node as FragmentSpreadNode).name.value}';
      (groups[key] ??= []).add(node);
    }
    return [
      for (final group in groups.values)
        if (group.first case final FieldNode field
            when field.selectionSet != null)
          _field(
            field,
            _expand(
              [
                for (final node in group.cast<FieldNode>())
                  ...?node.selectionSet?.selections,
              ],
              _fieldType(type, field),
              isMerged: group.length > 1,
            ),
          )
        else
          group.first,
    ];
  }

  FieldNode _field(FieldNode node, SelectionSetNode selectionSet) => FieldNode(
    name: node.name,
    alias: node.alias,
    arguments: node.arguments,
    directives: node.directives,
    selectionSet: selectionSet,
  );

  bool _isObject(String type) =>
      _types.getByName(type) is ObjectTypeDefinitionNode;

  /// The names of the object types that [type] stands for.
  Set<String> _objectTypes(NamedTypeNode type) =>
      switch (gql.getTypeByName(_types, type)) {
        UnionTypeDefinitionNode(:final types) => {
          for (final member in types) member.name.value,
        },
        InterfaceTypeDefinitionNode(:final name) => {
          for (final object
              in _types.types.values.whereType<ObjectTypeDefinitionNode>())
            if (object.interfaces.any((i) => i.name.value == name.value))
              object.name.value,
        },
        final other => {other.name.value},
      };

  /// The type of [field] on [type]. An unknown field gives an empty name: the
  /// visitor reports it.
  String _fieldType(String type, FieldNode field) {
    final fields = switch (_types.getByName(type)) {
      ObjectTypeDefinitionNode(:final fields) => fields,
      InterfaceTypeDefinitionNode(:final fields) => fields,
      _ => const <FieldDefinitionNode>[],
    };
    for (final definition in fields) {
      if (definition.name.value == field.name.value) {
        return gql.getTypeByName(_types, definition.type).name.value;
      }
    }
    return '';
  }
}
