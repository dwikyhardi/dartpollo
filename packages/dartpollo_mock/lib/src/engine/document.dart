import 'package:gql/ast.dart';
import 'package:gql/language.dart' as lang;
import 'package:source_span/source_span.dart';

import 'errors.dart';
import 'literals.dart';
import 'schema.dart';
import 'source.dart';
import 'suggestions.dart';
import 'values.dart';

/// A parsed operation document with the result of checking it.
class CheckedDocument {
  CheckedDocument(this.node, this.errors)
    : fragments = {
        for (final d in node.definitions.whereType<FragmentDefinitionNode>())
          d.name.value: d,
      },
      operations = [...node.definitions.whereType<OperationDefinitionNode>()];

  /// A document that is refused before it is read.
  CheckedDocument.refused(String message)
    : this(const DocumentNode(), [GraphQLError(message: message)]);

  final DocumentNode node;
  final List<GraphQLError> errors;
  final Map<String, FragmentDefinitionNode> fragments;
  final List<OperationDefinitionNode> operations;

  final Map<SelectionSetNode, int> _depths = Map.identity();

  /// How many fields deep [set] goes, without introspection. Only call this on
  /// a document without errors, which cannot contain fragment cycles.
  int depthOf(SelectionSetNode set) {
    final known = _depths[set];
    if (known != null) return known;
    var deepest = 0;
    for (final selection in set.selections) {
      final depth = switch (selection) {
        FieldNode(:final name) when name.value.startsWith('__') => 0,
        FieldNode(:final selectionSet) =>
          1 + (selectionSet == null ? 0 : depthOf(selectionSet)),
        InlineFragmentNode(:final selectionSet) => depthOf(selectionSet),
        FragmentSpreadNode(:final name) => depthOf(
          fragments[name.value]!.selectionSet,
        ),
        _ => 0,
      };
      if (depth > deepest) deepest = depth;
    }
    return _depths[set] = deepest;
  }
}

/// Parses and checks [source].
CheckedDocument checkSource(Schema schema, String source) {
  try {
    final document = lang.parseString(repairBlockStrings(source));
    if (document.definitions.isEmpty) {
      return CheckedDocument(document, const [
        GraphQLError(message: 'Syntax Error: Unexpected <EOF>.'),
      ]);
    }
    return checkDocument(schema, document);
  } on SourceSpanException catch (e) {
    final start = e.span?.start;
    return CheckedDocument(const DocumentNode(), [
      GraphQLError(
        message: 'Syntax Error: ${e.message}',
        locations: start == null
            ? null
            : [ErrorLocation(line: start.line + 1, column: start.column + 1)],
      ),
    ]);
  }
}

/// Checks [document] against [schema] with the validation rules of the
/// GraphQL specification.
CheckedDocument checkDocument(Schema schema, DocumentNode document) {
  final validator = _Validator(schema, document);
  try {
    validator.run();
  } on _Aborted catch (e) {
    validator.errors.add(GraphQLError(message: e.message));
  }
  return CheckedDocument(document, List.unmodifiable(validator.errors));
}

class _Aborted implements Exception {
  const _Aborted([
    this.message = 'This operation is too complex to validate.',
  ]);

  final String message;
}

typedef _Usage = ({
  NameNode name,
  TypeRef? type,
  bool hasDefault,
  SchemaType? oneOf,
});

/// What a fragment or operation uses directly.
class _Scope {
  final List<_Usage> variables = [];
  final List<NameNode> spreads = [];
}

typedef _Occurrence = ({SchemaType? parent, FieldNode node, FieldDef? field});

typedef _Conflict = ({
  String key,
  String reason,
  List<FieldNode> left,
  List<FieldNode> right,
});

class _Validator {
  _Validator(this.schema, this.document) : values = InputValues(schema);

  static const _maxErrors = 100;
  static const _maxSteps = 500000;
  static const _maxReason = 1000;
  static const _maxMessage = 2000;
  static const _maxLocations = 50;

  final Schema schema;
  final DocumentNode document;
  final InputValues values;
  final List<GraphQLError> errors = [];
  final Map<String, FragmentDefinitionNode> fragments = {};
  final Map<String, _Scope> scopes = {};
  int steps = 0;

  /// Counts work that can grow faster than the document, such as comparing
  /// fields with each other, and stops when there is too much.
  void step([int count = 1]) {
    steps += count;
    if (steps > _maxSteps) throw const _Aborted();
  }

  void report(
    String message, [
    Iterable<NameNode?> at = const [],
    int back = 0,
  ]) {
    // As in graphql-js: 100 errors, then one that says the rest is missing.
    if (errors.length >= _maxErrors) {
      throw const _Aborted(
        'Too many validation errors, error limit reached. Validation aborted.',
      );
    }
    errors.add(
      GraphQLError(
        // A fragment cycle names every fragment on its way.
        message: message.length > _maxMessage
            ? '${message.substring(0, _maxMessage)}...'
            : message,
        locations: locate(at.take(_maxLocations), back: back),
      ),
    );
  }

  void run() {
    final operations = <OperationDefinitionNode>[];
    final fragmentNodes = <FragmentDefinitionNode>[];
    for (final node in document.definitions) {
      switch (node) {
        case OperationDefinitionNode():
          operations.add(node);
        case FragmentDefinitionNode():
          fragmentNodes.add(node);
        case TypeDefinitionNode(:final name) ||
            TypeExtensionNode(:final name) ||
            DirectiveDefinitionNode(:final name):
          report('The "${name.value}" definition is not executable.', [name]);
        default:
          report('The schema definition is not executable.');
      }
    }

    final operationNames = <String, NameNode>{};
    for (final node in operations) {
      final name = node.name;
      if (name == null) {
        if (operations.length > 1) {
          report(
            'This anonymous operation must be the only defined operation.',
          );
        }
      } else if (operationNames[name.value] case final first?) {
        report(
          'There can be only one operation named "${name.value}".',
          [first, name],
        );
      } else {
        operationNames[name.value] = name;
      }
    }
    for (final node in fragmentNodes) {
      final name = node.name.value;
      if (fragments[name] case final first?) {
        report(
          'There can be only one fragment named "$name".',
          [first.name, node.name],
        );
      }
      fragments[name] = node;
    }
    _checkNesting(operations);

    fragmentNodes.forEach(_checkFragment);
    final used = <String>{};
    for (final node in operations) {
      used.addAll(_checkOperation(node));
    }
    for (final node in fragmentNodes) {
      if (!used.contains(node.name.value)) {
        report('Fragment "${node.name.value}" is never used.', [node.name], 9);
      }
    }
    _checkCycles();
  }

  /// Refuses a document that nests more than [maxNesting] selection sets deep
  /// once its fragments are put in place. The checks below and the executor
  /// follow fragments recursively, so a long chain of fragments would
  /// otherwise use up the stack.
  void _checkNesting(List<OperationDefinitionNode> operations) {
    // How deep a selection set goes itself, and each spread in it with how
    // deep that spread is. Without fragments the text is at most [maxNesting]
    // deep, so this recursion is safe.
    ({int own, List<(String, int)> spreads}) read(SelectionSetNode root) {
      final spreads = <(String, int)>[];
      var own = 0;
      void walk(SelectionSetNode set, int depth) {
        if (depth > own) own = depth;
        for (final selection in set.selections) {
          switch (selection) {
            case FieldNode(:final selectionSet?) ||
                InlineFragmentNode(:final selectionSet):
              walk(selectionSet, depth + 1);
            case FragmentSpreadNode(:final name):
              spreads.add((name.value, depth));
            default:
          }
        }
      }

      walk(root, 1);
      return (own: own, spreads: spreads);
    }

    final inside = {
      for (final MapEntry(:key, :value) in fragments.entries)
        key: read(value.selectionSet),
    };
    final nesting = <String, int>{};
    int deepest(({int own, List<(String, int)> spreads}) set) {
      var deepest = set.own;
      for (final (name, depth) in set.spreads) {
        // A fragment in a cycle counts as empty here: a cycle is an error.
        final total = depth + (nesting[name] ?? 0);
        if (total > deepest) deepest = total;
      }
      return deepest;
    }

    // Each fragment is measured after the fragments it spreads, with a stack
    // of its own instead of recursion.
    final open = <String>{};
    for (final start in fragments.keys) {
      if (nesting.containsKey(start)) continue;
      final stack = [(start, 0)];
      open.add(start);
      while (stack.isNotEmpty) {
        final (name, next) = stack.removeLast();
        final set = inside[name]!;
        if (next < set.spreads.length) {
          stack.add((name, next + 1));
          final target = set.spreads[next].$1;
          if (inside.containsKey(target) &&
              !nesting.containsKey(target) &&
              open.add(target)) {
            stack.add((target, 0));
          }
          continue;
        }
        nesting[name] = deepest(set);
        open.remove(name);
      }
    }
    final depths = [
      ...nesting.values,
      for (final node in operations) deepest(read(node.selectionSet)),
    ];
    if (depths.any((depth) => depth > maxNesting)) {
      throw const _Aborted(
        'This operation is nested more than $maxNesting levels deep, '
        'counting the fragments it uses.',
      );
    }
  }

  // --- Definitions ----------------------------------------------------------

  void _checkFragment(FragmentDefinitionNode node) {
    final scope = _Scope();
    scopes[node.name.value] = scope;
    final on = _typeCondition(
      node.typeCondition.on,
      (type) =>
          'Fragment "${node.name.value}" cannot condition on non composite '
          'type "$type".',
    );
    _checkDirectives(node.directives, 'FRAGMENT_DEFINITION', scope);
    _checkSelections(node.selectionSet, on, scope);
  }

  Set<String> _checkOperation(OperationDefinitionNode node) {
    final root = switch (node.type) {
      OperationType.query => schema.queryType,
      OperationType.mutation => schema.mutationType,
      OperationType.subscription => schema.subscriptionType,
    };
    if (root == null) {
      report(
        'The ${node.type.name} operation is not supported by the schema.',
      );
    }
    final scope = _Scope();
    final definitions = <String, VariableDefinitionNode>{};
    final types = <String, TypeRef>{};
    for (final definition in node.variableDefinitions) {
      final name = definition.variable.name;
      if (definitions[name.value] case final first?) {
        report(
          'There can be only one variable named "\$${name.value}".',
          [first.variable.name, name],
        );
        continue;
      }
      definitions[name.value] = definition;
      _checkDirectives(definition.directives, 'VARIABLE_DEFINITION', scope);
      final type = readTypeNode(definition.type);
      final typeName = _nameOf(definition.type);
      final named = schema.types[type.named];
      if (named == null) {
        _unknownType(typeName);
        continue;
      }
      types[name.value] = type;
      if (!named.isInput) {
        report(
          'Variable "\$${name.value}" cannot be non-input type "$type".',
          [typeName],
        );
        continue;
      }
      final defaultValue = definition.defaultValue?.value;
      if (defaultValue != null) {
        _checkValue(defaultValue, type, scope, at: name);
      }
    }
    _checkDirectives(node.directives, node.type.name.toUpperCase(), scope);
    _checkSelections(node.selectionSet, root, scope);

    final reached = <String>{};
    final usages = [...scope.variables];
    final pending = [...scope.spreads];
    while (pending.isNotEmpty) {
      step();
      final name = pending.removeLast().value;
      if (!reached.add(name)) continue;
      final fragment = scopes[name];
      if (fragment == null) continue;
      // Every operation looks at the fragments it uses again.
      step(fragment.variables.length + fragment.spreads.length);
      usages.addAll(fragment.variables);
      pending.addAll(fragment.spreads);
    }

    final operation = node.name?.value;
    final usedVariables = <String>{};
    for (final usage in usages) {
      final name = usage.name.value;
      usedVariables.add(name);
      if (!definitions.containsKey(name)) {
        report(
          operation == null
              ? 'Variable "\$$name" is not defined.'
              : 'Variable "\$$name" is not defined by operation "$operation".',
          [usage.name],
          1,
        );
        continue;
      }
      final type = types[name];
      final expected = usage.type;
      if (type == null || expected == null) continue;
      final defaultValue = definitions[name]!.defaultValue?.value;
      final at = [definitions[name]!.variable.name, usage.name];
      if (!_allowed(type, defaultValue, expected, usage.hasDefault)) {
        report(
          'Variable "\$$name" of type "$type" used in position expecting type '
          '"$expected".',
          at,
          1,
        );
      }
      if (usage.oneOf != null && !type.isNonNull) {
        report(
          'Variable "\$$name" is of type "$type" but must be non-nullable to '
          'be used for OneOf Input Object "${usage.oneOf}".',
          at,
          1,
        );
      }
    }
    for (final MapEntry(key: name, value: definition) in definitions.entries) {
      if (!usedVariables.contains(name)) {
        report(
          operation == null
              ? 'Variable "\$$name" is never used.'
              : 'Variable "\$$name" is never used in operation "$operation".',
          [definition.variable.name],
          1,
        );
      }
    }
    return reached;
  }

  bool _allowed(
    TypeRef type,
    ValueNode? defaultValue,
    TypeRef expected,
    bool hasDefault,
  ) {
    if (expected is NonNullRef && type is! NonNullRef) {
      final hasValue = defaultValue != null && defaultValue is! NullValueNode;
      return (hasValue || hasDefault) && schema.isSubType(type, expected.of);
    }
    return schema.isSubType(type, expected);
  }

  void _checkCycles() {
    final done = <String>{};
    final path = <NameNode>[];
    final positions = <String, int>{};

    void visit(String name) {
      if (!done.add(name)) return;
      // Only a fragment cycle gets here, which _checkNesting may not measure.
      if (path.length > maxNesting) throw const _Aborted();
      positions[name] = path.length;
      for (final spread in scopes[name]?.spreads ?? const <NameNode>[]) {
        final start = positions[spread.value];
        path.add(spread);
        if (start == null) {
          if (fragments.containsKey(spread.value)) visit(spread.value);
        } else {
          final cycle = path.sublist(start);
          final via = cycle
              .take(cycle.length - 1)
              .map((n) => '"${n.value}"')
              .join(', ');
          report(
            'Cannot spread fragment "${spread.value}" within itself'
            '${via.isEmpty ? '' : ' via $via'}.',
            cycle,
            3,
          );
        }
        path.removeLast();
      }
      positions.remove(name);
    }

    fragments.keys.forEach(visit);
  }

  // --- Selections -----------------------------------------------------------

  void _checkSelections(
    SelectionSetNode set,
    SchemaType? parent,
    _Scope scope,
  ) {
    if (set.selections.isEmpty) {
      report('Syntax Error: Expected Name, found "}".');
      return;
    }
    _visitSelections(set, parent, scope);
    if (set.selections.length > 1 ||
        set.selections.first is InlineFragmentNode) {
      _checkConflicts(set, parent);
    }
  }

  void _visitSelections(
    SelectionSetNode set,
    SchemaType? parent,
    _Scope scope,
  ) {
    for (final selection in set.selections) {
      switch (selection) {
        case FieldNode():
          _checkField(selection, parent, scope);
        case InlineFragmentNode(:final typeCondition):
          var type = parent;
          if (typeCondition != null) {
            type = _typeCondition(
              typeCondition.on,
              (type) =>
                  'Fragment cannot condition on non composite type "$type".',
            );
            if (type != null && parent != null && !_overlap(type, parent)) {
              report(
                'Fragment cannot be spread here as objects of type "$parent" '
                'can never be of type "$type".',
                [typeCondition.on.name],
                7,
              );
            }
          }
          _checkDirectives(selection.directives, 'INLINE_FRAGMENT', scope);
          if (selection.selectionSet.selections.isEmpty) {
            report('Syntax Error: Expected Name, found "}".');
          }
          _visitSelections(selection.selectionSet, type, scope);
        case FragmentSpreadNode(:final name):
          scope.spreads.add(name);
          _checkDirectives(selection.directives, 'FRAGMENT_SPREAD', scope);
          final fragment = fragments[name.value];
          if (fragment == null) {
            report('Unknown fragment "${name.value}".', [name]);
            continue;
          }
          final type = schema.types[fragment.typeCondition.on.name.value];
          if (type != null &&
              type.isComposite &&
              parent != null &&
              !_overlap(type, parent)) {
            report(
              'Fragment "${name.value}" cannot be spread here as objects of '
              'type "$parent" can never be of type "$type".',
              [name],
              3,
            );
          }
      }
    }
  }

  bool _overlap(SchemaType a, SchemaType b) {
    if (a.name == b.name) return true;
    if (!a.isComposite || !b.isComposite) return true;
    return schema.possibleTypes(a).any((t) => schema.isPossible(b, t.name));
  }

  void _checkField(FieldNode node, SchemaType? parent, _Scope scope) {
    final name = node.name.value;
    final field = parent == null ? null : schema.fieldOf(parent, name);
    final at = [node.alias ?? node.name];
    if (parent != null && field == null) {
      report(
        'Cannot query field "$name" on type "$parent".'
        '${_fieldHint(parent, name)}',
        at,
      );
    }
    final owner = name.startsWith('__') ? '<meta>' : '$parent';
    _checkArguments(
      node.arguments,
      field?.args,
      '$owner.$name',
      'field "$owner.$name"',
      scope,
      at,
    );
    _checkDirectives(node.directives, 'FIELD', scope);
    if (name == '__schema' || name == '__type') {
      if (_introspectsTooDeep(node, 0, {}, 0)) {
        report('Maximum introspection depth exceeded', at);
        return;
      }
    }

    final set = node.selectionSet;
    final type = field == null ? null : schema.types[field.type.named];
    if (type != null) {
      if (type.isLeaf && set != null) {
        report(
          'Field "$name" must not have a selection since type '
          '"${field!.type}" has no subfields.',
          at,
        );
      } else if (!type.isLeaf && set == null) {
        report(
          'Field "$name" of type "${field!.type}" must have a selection of '
          'subfields. Did you mean "$name { ... }"?',
          at,
        );
      }
    }
    if (set != null) {
      _checkSelections(set, (type?.isComposite ?? false) ? type : null, scope);
    }
  }

  String _fieldHint(SchemaType parent, String name) {
    if (parent.isAbstract) {
      final usage = <String, int>{};
      for (final type in schema.possibleTypes(parent)) {
        if (!type.fields.containsKey(name)) continue;
        usage[type.name] = 1;
        for (final interface in type.interfaces) {
          if (schema.types[interface]!.fields.containsKey(name)) {
            usage[interface] = (usage[interface] ?? 0) + 1;
          }
        }
      }
      if (usage.isNotEmpty) {
        final names = usage.keys.toList()
          ..sort((a, b) {
            final difference = usage[b]! - usage[a]!;
            if (difference != 0) return difference;
            if (schema.isSubType(NamedRef(b), NamedRef(a))) return -1;
            if (schema.isSubType(NamedRef(a), NamedRef(b))) return 1;
            return naturalCompare(a, b);
          });
        return didYouMean(names, 'to use an inline fragment on');
      }
    }
    return didYouMean(suggest(name, parent.fields.keys));
  }

  bool _introspectsTooDeep(
    SelectionNode node,
    int depth,
    Set<String> seen,
    int nesting,
  ) {
    // Only a fragment cycle gets here, which _checkNesting may not measure.
    if (nesting > maxNesting) throw const _Aborted();
    var level = depth;
    SelectionSetNode? set;
    switch (node) {
      case FieldNode():
        if (const {
          'fields',
          'interfaces',
          'possibleTypes',
          'inputFields',
        }.contains(node.name.value)) {
          if (++level >= 3) return true;
        }
        set = node.selectionSet;
      case InlineFragmentNode():
        set = node.selectionSet;
      case FragmentSpreadNode(:final name):
        if (!seen.add('${name.value}@$level')) return false;
        set = fragments[name.value]?.selectionSet;
    }
    return set?.selections.any(
          (s) => _introspectsTooDeep(s, level, seen, nesting + 1),
        ) ??
        false;
  }

  SchemaType? _typeCondition(
    NamedTypeNode node,
    String Function(SchemaType type) message,
  ) {
    final type = schema.types[node.name.value];
    if (type == null) {
      _unknownType(node.name);
      return null;
    }
    if (!type.isComposite) {
      report(message(type), [node.name]);
      return null;
    }
    return type;
  }

  void _unknownType(NameNode name) => report(
    'Unknown type "${name.value}".'
    '${didYouMean(suggest(name.value, schema.types.keys))}',
    [name],
  );

  static NameNode _nameOf(TypeNode node) => switch (node) {
    ListTypeNode(:final type) => _nameOf(type),
    _ => (node as NamedTypeNode).name,
  };

  // --- Arguments and directives ---------------------------------------------

  void _checkDirectives(
    List<DirectiveNode> nodes,
    String location,
    _Scope scope,
  ) {
    final seen = <String, NameNode>{};
    for (final node in nodes) {
      final name = node.name.value;
      final directive = schema.directives[name];
      if (directive == null) {
        report('Unknown directive "@$name".', [node.name], 1);
      } else {
        if (!directive.locations.contains(location)) {
          report(
            'Directive "@$name" may not be used on $location.',
            [node.name],
            1,
          );
        }
        if (seen[name] case final first? when !directive.repeatable) {
          report(
            'The directive "@$name" can only be used once at this location.',
            [first, node.name],
            1,
          );
        }
        seen[name] = node.name;
      }
      _checkArguments(
        node.arguments,
        directive?.args,
        '@$name',
        'directive "@$name"',
        scope,
        [node.name],
        back: 1,
      );
    }
  }

  void _checkArguments(
    List<ArgumentNode> nodes,
    Map<String, InputDef>? definitions,
    String owner,
    String described,
    _Scope scope,
    List<NameNode> at, {
    int back = 0,
  }) {
    final given = <String, List<NameNode>>{};
    for (final node in nodes) {
      final name = node.name.value;
      given.putIfAbsent(name, () => []).add(node.name);
      final definition = definitions?[name];
      if (definitions != null && definition == null) {
        report(
          'Unknown argument "$name" on $described.'
          '${didYouMean(suggest(name, definitions.keys))}',
          [node.name],
        );
      }
      _checkValue(
        node.value,
        definition?.type,
        scope,
        at: node.name,
        hasDefault: definition?.defaultValue != null,
      );
    }
    for (final MapEntry(:key, :value) in given.entries) {
      if (value.length > 1) {
        report('There can be only one argument named "$key".', value);
      }
    }
    for (final definition in definitions?.values ?? const <InputDef>[]) {
      if (definition.isRequired && !given.containsKey(definition.name)) {
        report(
          'Argument "$owner(${definition.name}:)" of type '
          '"${definition.type}" is required, but it was not provided.',
          at,
          back,
        );
      }
    }
  }

  void _checkValue(
    ValueNode node,
    TypeRef? type,
    _Scope scope, {
    required NameNode at,
    bool hasDefault = false,
  }) {
    _collectVariables(node, type, scope, hasDefault: hasDefault);
    if (type == null || node is VariableNode) return;
    if (!schema.types.containsKey(type.named)) return;
    values.fromLiteral(node, type, null, (message, _) => report(message, [at]));
  }

  void _collectVariables(
    ValueNode node,
    TypeRef? type,
    _Scope scope, {
    bool hasDefault = false,
    SchemaType? oneOf,
  }) {
    switch (node) {
      case VariableNode(:final name):
        scope.variables.add((
          name: name,
          type: type,
          hasDefault: hasDefault,
          oneOf: oneOf,
        ));
      case ListValueNode():
        final nullable = type?.nullable;
        final item = nullable is ListRef ? nullable.of : nullable;
        for (final value in node.values) {
          _collectVariables(value, item, scope);
        }
      case ObjectValueNode():
        final named = type == null ? null : schema.types[type.named];
        final input = named?.kind == TypeKind.inputObject ? named : null;
        final seen = <String, NameNode>{};
        for (final field in node.fields) {
          final name = field.name.value;
          if (seen[name] case final first?) {
            report(
              'There can be only one input field named "$name".',
              [first, field.name],
            );
          }
          seen[name] = field.name;
          final definition = input?.inputFields[name];
          _collectVariables(
            field.value,
            definition?.type,
            scope,
            hasDefault: definition?.defaultValue != null,
            oneOf: (input?.isOneOf ?? false) ? input : null,
          );
        }
      default:
        break;
    }
  }

  // --- Overlapping fields ---------------------------------------------------

  final Map<SelectionSetNode, Map<String?, Map<String, List<_Occurrence>>>>
  _collected = Map.identity();
  // By identity: equal nodes, such as many "a: name", have equal hash codes.
  final Map<FieldNode, Map<FieldNode, _Conflict?>> _compared = Map.identity();
  final Map<FieldNode, Map<FieldNode, _Conflict?>> _comparedApart =
      Map.identity();

  void _checkConflicts(SelectionSetNode set, SchemaType? parent) {
    for (final MapEntry(:key, value: fields) in _fieldsIn(
      set,
      parent,
    ).entries) {
      for (var i = 0; i < fields.length; i++) {
        for (var j = i + 1; j < fields.length; j++) {
          step();
          if (_compared[fields[i].node]?.containsKey(fields[j].node) ?? false) {
            continue;
          }
          final conflict = _compare(
            key,
            fields[i],
            fields[j],
            exclusive: false,
          );
          if (conflict == null) continue;
          report(
            'Fields "${conflict.key}" conflict because ${conflict.reason}. Use '
            'different aliases on the fields to fetch both if this was '
            'intentional.',
            [
              for (final n in [...conflict.left, ...conflict.right])
                n.alias ?? n.name,
            ],
          );
        }
      }
    }
  }

  /// The fields of [set] by response name, with every fragment expanded.
  Map<String, List<_Occurrence>> _fieldsIn(
    SelectionSetNode set,
    SchemaType? parent,
  ) {
    final byType = _collected.putIfAbsent(set, () => {});
    final known = byType[parent?.name];
    if (known != null) return known;
    final fields = <String, List<_Occurrence>>{};
    final visited = <String>{};

    void collect(SelectionSetNode set, SchemaType? parent, [int depth = 0]) {
      // Only a fragment cycle gets here, which _checkNesting may not measure.
      if (depth > maxNesting) throw const _Aborted();
      for (final selection in set.selections) {
        step();
        switch (selection) {
          case FieldNode():
            fields
                .putIfAbsent(
                  (selection.alias ?? selection.name).value,
                  () => [],
                )
                .add((
                  parent: parent,
                  node: selection,
                  field: parent == null
                      ? null
                      : schema.fieldOf(parent, selection.name.value),
                ));
          case InlineFragmentNode(:final typeCondition, :final selectionSet):
            collect(
              selectionSet,
              typeCondition == null
                  ? parent
                  : schema.types[typeCondition.on.name.value],
              depth + 1,
            );
          case FragmentSpreadNode(:final name):
            final fragment = fragments[name.value];
            if (fragment != null && visited.add(name.value)) {
              collect(
                fragment.selectionSet,
                schema.types[fragment.typeCondition.on.name.value],
                depth + 1,
              );
            }
        }
      }
    }

    collect(set, parent);
    return byType[parent?.name] = fields;
  }

  _Conflict? _compare(
    String key,
    _Occurrence a,
    _Occurrence b, {
    required bool exclusive,
  }) {
    final results = (exclusive ? _comparedApart : _compared).putIfAbsent(
      a.node,
      Map.identity,
    );
    if (results.containsKey(b.node)) return results[b.node];
    // Cyclic fragments come back to the same pair.
    results[b.node] = null;
    step();
    return results[b.node] = _findConflict(key, a, b, exclusive: exclusive);
  }

  _Conflict? _findConflict(
    String key,
    _Occurrence a,
    _Occurrence b, {
    required bool exclusive,
  }) {
    if (identical(a.node, b.node)) return null;
    _Conflict because(String reason) =>
        (key: key, reason: reason, left: [a.node], right: [b.node]);

    final cannotMeet =
        exclusive ||
        (a.parent?.name != b.parent?.name &&
            a.parent?.kind == TypeKind.object &&
            b.parent?.kind == TypeKind.object);
    if (!cannotMeet) {
      final nameA = a.node.name.value;
      final nameB = b.node.name.value;
      if (nameA != nameB) {
        return because('"$nameA" and "$nameB" are different fields');
      }
      if (!_sameArguments(a.node.arguments, b.node.arguments)) {
        return because('they have differing arguments');
      }
    }
    final typeA = a.field?.type;
    final typeB = b.field?.type;
    if (typeA != null && typeB != null && _typesConflict(typeA, typeB)) {
      return because('they return conflicting types "$typeA" and "$typeB"');
    }
    final setA = a.node.selectionSet;
    final setB = b.node.selectionSet;
    if (setA == null || setB == null) return null;

    final left = _fieldsIn(setA, schema.types[typeA?.named]);
    final right = _fieldsIn(setB, schema.types[typeB?.named]);
    final conflicts = <_Conflict>[];
    for (final MapEntry(key: name, value: fieldsA) in left.entries) {
      for (final fieldA in fieldsA) {
        for (final fieldB in right[name] ?? const <_Occurrence>[]) {
          final conflict = _compare(
            name,
            fieldA,
            fieldB,
            exclusive: cannotMeet,
          );
          if (conflict != null) conflicts.add(conflict);
        }
      }
    }
    if (conflicts.isEmpty) return null;
    final reason = conflicts
        .take(20)
        .map((c) => 'subfields "${c.key}" conflict because ${c.reason}')
        .join(' and ');
    return (
      key: key,
      reason: reason.length > _maxReason
          ? '${reason.substring(0, _maxReason)}...'
          : reason,
      left: [a.node, for (final c in conflicts.take(19)) ...c.left],
      right: [b.node, for (final c in conflicts.take(19)) ...c.right],
    );
  }

  static bool _sameArguments(List<ArgumentNode> a, List<ArgumentNode> b) {
    if (a.length != b.length) return false;
    final other = {for (final arg in b) arg.name.value: arg.value};
    return a.every((arg) {
      final value = other[arg.name.value];
      return value != null && _key(arg.value) == _key(value);
    });
  }

  static String _key(ValueNode node) => switch (node) {
    ObjectValueNode(:final fields) =>
      '{${(fields.map((f) => '${f.name.value}:${_key(f.value)}').toList()..sort()).join(',')}}',
    ListValueNode(:final values) => '[${values.map(_key).join(',')}]',
    _ => printLiteral(node, whole: true),
  };

  bool _typesConflict(TypeRef a, TypeRef b) {
    if (a == b) return false;
    if (a is ListRef) return b is! ListRef || _typesConflict(a.of, b.of);
    if (b is ListRef) return true;
    if (a is NonNullRef) return b is! NonNullRef || _typesConflict(a.of, b.of);
    if (b is NonNullRef) return true;
    final typeA = schema.types[a.named];
    final typeB = schema.types[b.named];
    return (typeA?.isLeaf ?? false) || (typeB?.isLeaf ?? false);
  }
}
