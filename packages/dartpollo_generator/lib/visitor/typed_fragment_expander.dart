import 'package:collection/collection.dart' show ListEquality;
import 'package:dartpollo_generator/generator/data/class_definition.dart';
import 'package:dartpollo_generator/generator/graphql_helpers.dart' as gql;
import 'package:dartpollo_generator/visitor/type_definition_node_visitor.dart';
import 'package:gql/ast.dart';

/// What a selection set selects for every object of its type, and its inline
/// fragments for some of them.
typedef _Parts = ({
  List<SelectionNode> common,
  List<InlineFragmentNode> typed,
});

/// A field that the server can leave out, because it has `@include` or `@skip`
/// or comes from an inline fragment that does. Its property is nullable.
class OptionalFieldNode extends FieldNode {
  /// Makes [node] optional.
  OptionalFieldNode(
    FieldNode node, {
    this.conditions = const [],
    SelectionSetNode? selectionSet,
  }) : super(
         name: node.name,
         alias: node.alias,
         arguments: node.arguments,
         directives: node.directives,
         selectionSet: selectionSet ?? node.selectionSet,
       );

  /// The directives that must all select the field. Empty when it stands for
  /// fields with different ones.
  final List<DirectiveNode> conditions;
}

/// An inline fragment on an interface, for all [objectTypes] that get no fields
/// from another inline fragment. They share one class.
class SharedFragmentNode extends InlineFragmentNode {
  /// Makes [objectTypes] share the fields in [selectionSet].
  const SharedFragmentNode({
    required super.typeCondition,
    required super.selectionSet,
    required this.objectTypes,
  });

  /// The names of the object types.
  final List<String> objectTypes;
}

/// Puts the fields of inline fragments in the classes that the results get.
///
/// A result gets the class of its object type, or the class of the field. So
/// the fields of an inline fragment that applies to every result join the
/// class of the field. An inline fragment on an interface or a union becomes
/// one for each object type, or a [SharedFragmentNode].
///
/// A named fragment becomes a mixin, and a mixin cannot have a class for each
/// object type. Its inline fragments move to the places that spread it.
///
/// The result is only for the generation of classes, the document to send
/// stays as it is.
class TypedFragmentExpander {
  /// Prepares the fragments in [definitions]. [isSimpleNaming] tells that the
  /// name of a class does not depend on the place that selects it.
  TypedFragmentExpander(
    this._types,
    this._definitions, {
    this._isSimpleNaming = false,
  }) : _fragments = {
         for (final fragment
             in _definitions
                 .whereType<FragmentDefinitionNode>()
                 .toList()
                 .reversed)
           fragment.name.value: fragment,
       };

  final TypeDefinitionNodeVisitor _types;
  final List<DefinitionNode> _definitions;
  final bool _isSimpleNaming;
  final Map<String, FragmentDefinitionNode> _fragments;
  final Map<FragmentDefinitionNode, _Parts> _parts = Map.identity();
  final Map<String, Set<String>> _objects = {};

  /// The definitions with only inline fragments on the object types of a union
  /// or an interface. [rootType] is the type of the operations.
  List<DefinitionNode> expand(String rootType) => [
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

  FragmentDefinitionNode? _expandFragment(FragmentDefinitionNode node) {
    final common = _partsOf(node).common;
    if (common.isEmpty) return null;
    return FragmentDefinitionNode(
      name: node.name,
      typeCondition: node.typeCondition,
      directives: node.directives,
      selectionSet: SelectionSetNode(
        selections: _merge(common, node.typeCondition.on.name.value),
      ),
    );
  }

  _Parts _partsOf(FragmentDefinitionNode fragment) =>
      _parts[fragment] ??= _split(
        fragment.selectionSet.selections,
        fragment.typeCondition.on.name.value,
      );

  _Parts _split(List<SelectionNode> selections, String type) {
    final common = <SelectionNode>[];
    final typed = <InlineFragmentNode>[];

    void add(List<SelectionNode> selections, List<DirectiveNode> outer) {
      for (final node in selections) {
        switch (node) {
          case InlineFragmentNode(:final selectionSet):
            final conditions = [...outer, ..._conditionsOf(node.directives)];
            if (_isAlways(type, node.typeCondition?.on.name.value ?? type)) {
              add(selectionSet.selections, conditions);
            } else {
              typed.add(
                outer.isNotEmpty
                    ? InlineFragmentNode(
                        typeCondition: node.typeCondition,
                        selectionSet: SelectionSetNode(
                          selections: [_optional(selectionSet, conditions)],
                        ),
                      )
                    : node,
              );
            }
          case FragmentSpreadNode():
            final fragment = _fragments[node.name.value];
            if (fragment == null) {
              common.add(node);
              continue;
            }
            final parts = _partsOf(fragment);
            if (outer.isNotEmpty) {
              // The fields of a mixin cannot be optional in one place only.
              add(parts.common, outer);
            } else if (parts.common.isNotEmpty) {
              common.add(node);
            }
            add(parts.typed, outer);
          case FieldNode():
            final conditions = [
              ...outer,
              if (node is OptionalFieldNode)
                ...node.conditions
              else
                ..._conditionsOf(node.directives),
            ];
            common.add(
              conditions.isEmpty
                  ? node
                  : OptionalFieldNode(node, conditions: conditions),
            );
        }
      }
    }

    add(selections, const []);
    return (common: _inlineClashes(common), typed: typed);
  }

  /// [inherited] has the fields of the class that the class of these
  /// [selections] extends.
  SelectionSetNode _expand(
    List<SelectionNode> selections,
    String type, {
    Map<String, FieldNode> inherited = const {},
  }) {
    // The field of these selections does not exist. The visitor reports it.
    if (type.isEmpty) return SelectionSetNode(selections: selections);

    final (common: split, :typed) = _split(selections, type);
    final common = _inlineClashes(split, inherited: inherited);
    final merged = _merge(
      common.expand(_withNestedSpreads).toList(),
      type,
      inherited: inherited,
    );
    if (typed.isEmpty || _isObject(type)) {
      return SelectionSetNode(selections: merged);
    }

    final possible = _objectTypes(type);
    final nodesOf = <String, List<InlineFragmentNode>>{};
    for (final node in typed) {
      for (final object in _objectTypes(node.typeCondition!.on.name.value)) {
        if (possible.contains(object)) (nodesOf[object] ??= []).add(node);
      }
    }
    final provided = {
      for (final MapEntry(:key, :value) in _fieldsOf(common).entries)
        key: value.values.first,
    };
    // The class of a field can have the name of its type, or its own.
    final taken = {
      for (final field in merged.whereType<FieldNode>())
        if (field.selectionSet != null) ...[
          // The visitor reports a field that does not exist.
          if (gql.fieldTypeName(_types, type, field) case final name
              when name.isNotEmpty)
            _className(name),
          _className(_responseName(field)),
        ],
    };
    // An interface can have hundreds of object types.
    final sharedBy = Map<InlineFragmentNode, List<String>>.identity();
    for (final node in typed) {
      if (_canShare(node, taken, provided)) sharedBy[node] = [];
    }
    nodesOf.removeWhere((object, nodes) {
      final shared = nodes.length == 1 ? sharedBy[nodes.single] : null;
      shared?.add(object);
      return shared != null;
    });
    sharedBy.removeWhere((_, objects) => objects.isEmpty);
    return SelectionSetNode(
      selections: [
        ...merged,
        for (final MapEntry(key: node, value: objects) in sharedBy.entries)
          SharedFragmentNode(
            typeCondition: node.typeCondition,
            objectTypes: objects,
            selectionSet: _expand(
              _isConditional(node)
                  ? [_optional(node.selectionSet, node.directives)]
                  : node.selectionSet.selections,
              node.typeCondition!.on.name.value,
              inherited: provided,
            ),
          ),
        for (final MapEntry(key: object, value: nodes) in nodesOf.entries)
          InlineFragmentNode(
            typeCondition: TypeConditionNode(
              on: NamedTypeNode(name: NameNode(value: object)),
            ),
            selectionSet: _expand(
              [
                for (final node in nodes)
                  // The server sends this type also without the fields of the
                  // inline fragment. The fields of a single one on the type
                  // itself keep the types they always had.
                  if (_isConditional(node) &&
                      (nodes.length > 1 ||
                          node.typeCondition!.on.name.value != object))
                    _optional(node.selectionSet, node.directives)
                  else
                    ...node.selectionSet.selections,
              ],
              object,
              inherited: provided,
            ),
          ),
      ],
    );
  }

  /// Whether one class can have the fields of [node] for each object type. Its
  /// name must not be [taken]. A field in [provided] can have another type in
  /// the interface than in the objects, and a named fragment on an object type
  /// can bring a field that the interface does not have.
  bool _canShare(
    InlineFragmentNode node,
    Set<String> taken,
    Map<String, FieldNode> provided,
  ) {
    final type = node.typeCondition!.on.name.value;
    if (_isSimpleNaming ||
        taken.contains(_className(type)) ||
        _types.getByName(type) is! InterfaceTypeDefinitionNode) {
      return false;
    }
    final (:common, :typed) = _split(node.selectionSet.selections, type);
    return typed.isEmpty &&
        _fieldsOf(common).entries.every(
          (entry) => entry.value.values.every(
            (field) =>
                field.name.value.startsWith('__') ||
                !provided.containsKey(entry.key) &&
                    gql.fieldTypeName(_types, type, field).isNotEmpty,
          ),
        );
  }

  String _className(String name) => ClassName(name: name).namePrintable;

  /// [node], and the spreads inside the fragment that it spreads. A mixin
  /// cannot have mixins, so a class needs them all.
  Iterable<SelectionNode> _withNestedSpreads(SelectionNode node) => [
    node,
    if (node is FragmentSpreadNode)
      if (_fragments[node.name.value] case final fragment?)
        ..._partsOf(
          fragment,
        ).common.whereType<FragmentSpreadNode>().expand(_withNestedSpreads),
  ];

  /// [common] with one field for each response name.
  List<SelectionNode> _merge(
    List<SelectionNode> common,
    String type, {
    Map<String, FieldNode> inherited = const {},
  }) {
    final groups = <String, List<SelectionNode>>{};
    for (final node in common) {
      final key = node is FieldNode
          ? _responseName(node)
          : '...${(node as FragmentSpreadNode).name.value}';
      (groups[key] ??= []).add(node);
    }
    return [
      for (final MapEntry(:key, value: group) in groups.entries)
        if (group.first case final FieldNode first)
          _mergeFields(
            group.cast(),
            type,
            isOptional: inherited[key] == null
                ? group.every((node) => node is OptionalFieldNode)
                : inherited[key] is OptionalFieldNode,
            first: first,
            inherited: inherited[key],
          )
        else
          group.first,
    ];
  }

  FieldNode _mergeFields(
    List<FieldNode> group,
    String type, {
    required bool isOptional,
    required FieldNode first,
    FieldNode? inherited,
  }) {
    // The server sends the object also when only another of these fields asks
    // for it, and then without the selections of [node].
    bool canLack(OptionalFieldNode node) => [...group, ?inherited].any(
      (other) =>
          other is! OptionalFieldNode ||
          !_isSame(other.conditions, node.conditions),
    );

    final selectionSet = first.selectionSet == null
        ? null
        : _expand([
            for (final node in group)
              if (node.selectionSet case final selectionSet?)
                if (node is OptionalFieldNode && canLack(node))
                  _optional(selectionSet, node.conditions)
                else
                  ...selectionSet.selections,
          ], gql.fieldTypeName(_types, type, first));
    return isOptional
        ? OptionalFieldNode(first, selectionSet: selectionSet)
        : FieldNode(
            name: first.name,
            alias: first.alias,
            arguments: first.arguments,
            directives: first.directives,
            selectionSet: selectionSet,
          );
  }

  /// Replaces the spreads in [common] whose mixin has a field that the class,
  /// or another mixin, has with a different type. A field in [inherited] must
  /// be optional in both or in neither.
  List<SelectionNode> _inlineClashes(
    List<SelectionNode> common, {
    Map<String, FieldNode> inherited = const {},
  }) {
    if (!common.any((node) => node is FragmentSpreadNode)) return common;
    final clashing = {
      for (final MapEntry(:key, value: owners) in _fieldsOf(common).entries)
        if (owners.length > 1 &&
                !_isSimpleNaming &&
                owners.values.any((field) => field.selectionSet != null) ||
            [
                  ...owners.values,
                  ?inherited[key],
                ].map((f) => f is OptionalFieldNode).toSet().length >
                1)
          key,
    };
    if (clashing.isEmpty) return common;
    return _inlineClashes([
      for (final node in common)
        if (node is FragmentSpreadNode &&
            _fieldsOf([node]).keys.any(clashing.contains))
          ..._partsOf(_fragments[node.name.value]!).common
        else
          node,
    ], inherited: inherited);
  }

  /// The fields in [selections] by response name, and by the name of the
  /// fragment that has them. That name is empty for a field outside a fragment.
  Map<String, Map<String, FieldNode>> _fieldsOf(
    List<SelectionNode> selections, [
    String owner = '',
    Map<String, Map<String, FieldNode>>? result,
  ]) {
    final fields = result ?? {};
    for (final node in selections) {
      if (node is FieldNode) {
        final owners = fields[_responseName(node)] ??= {};
        final other = owners[owner];
        if (other == null || node is! OptionalFieldNode) {
          owners[owner] = node;
        } else if (other is OptionalFieldNode &&
            !_isSame(other.conditions, node.conditions)) {
          owners[owner] = OptionalFieldNode(other);
        }
      } else if (node is FragmentSpreadNode) {
        final fragment = _fragments[node.name.value];
        if (fragment == null) continue;
        _fieldsOf(_partsOf(fragment).common, node.name.value, fields);
      }
    }
    return fields;
  }

  String _responseName(FieldNode node) => (node.alias ?? node.name).value;

  bool _isConditional(InlineFragmentNode node) =>
      _conditionsOf(node.directives).isNotEmpty;

  Iterable<DirectiveNode> _conditionsOf(List<DirectiveNode> directives) =>
      directives.where(
        (directive) => const {'include', 'skip'}.contains(directive.name.value),
      );

  bool _isSame(List<DirectiveNode> a, List<DirectiveNode> b) =>
      const ListEquality<DirectiveNode>().equals(a, b);

  InlineFragmentNode _optional(
    SelectionSetNode selectionSet,
    List<DirectiveNode> conditions,
  ) => InlineFragmentNode(directives: conditions, selectionSet: selectionSet);

  bool _isObject(String type) =>
      _types.getByName(type) is ObjectTypeDefinitionNode;

  /// Whether every object of [type] is also a [condition].
  bool _isAlways(String type, String condition) =>
      type == condition ||
      switch (_types.getByName(type)) {
        ObjectTypeDefinitionNode() => _objectTypes(condition).contains(type),
        InterfaceTypeDefinitionNode(:final interfaces) => interfaces.any(
          (i) => i.name.value == condition,
        ),
        _ => false,
      };

  /// The names of the object types that [type] stands for.
  Set<String> _objectTypes(String type) =>
      _objects[type] ??= switch (gql.getTypeByName(
        _types,
        NamedTypeNode(name: NameNode(value: type)),
      )) {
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
}
