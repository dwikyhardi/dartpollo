import 'dart:collection';
import 'dart:convert';

import 'package:gql/ast.dart';

import 'document.dart';
import 'errors.dart';
import 'introspection.dart';
import 'literals.dart';
import 'schema.dart';
import 'values.dart';

/// One field that needs a value.
class FieldCall {
  FieldCall._(
    this.schema,
    this.operation,
    this.parentType,
    this.source,
    this.field,
    this.args,
    this._path,
    this._nodes,
    this._executor,
  );

  final Schema schema;
  final OperationDefinitionNode operation;

  /// The object type the field belongs to.
  final SchemaType parentType;

  /// The value that was returned for the parent object.
  final Object? source;

  final FieldDef field;
  final Map<String, Object?> args;
  final _Path _path;
  final List<FieldNode> _nodes;
  final _Execution _executor;

  /// Response keys and list positions from the root to this field.
  List<Object> get path => _path.toList();

  /// Whether this is a field of the query or mutation type itself.
  bool get isRoot => _path.previous == null;

  /// The name of the field in the response.
  String get responseKey => _path.key as String;

  String? get operationName => operation.name?.value;

  /// The names of the fields selected below this one, for any type.
  Set<String> get selectedFields {
    final names = <String>{};
    final seen = <String>{};
    void visit(SelectionSetNode set) {
      for (final selection in set.selections) {
        switch (selection) {
          case FieldNode(:final name):
            names.add(name.value);
          case InlineFragmentNode(:final selectionSet):
            visit(selectionSet);
          case FragmentSpreadNode(:final name):
            if (seen.add(name.value)) {
              visit(_executor.document.fragments[name.value]!.selectionSet);
            }
        }
      }
    }

    for (final node in _nodes) {
      if (node.selectionSet case final set?) visit(set);
    }
    return names;
  }
}

/// Thrown by a resolver to put an error on its field.
class FieldFailure implements Exception {
  const FieldFailure(this.message, {this.extensions});

  final String message;
  final Map<String, Object?>? extensions;

  @override
  String toString() => message;
}

/// Thrown when an operation asks for more than the configured limit.
class TooExpensive implements Exception {
  TooExpensive.fields(int limit)
    : message =
          'This operation asks for more than $limit fields, the limit of this '
          'server. Ask for fewer items or fewer nested lists.';

  TooExpensive.bytes(int limit)
    : message =
          'The answer to this operation is larger than $limit bytes, the '
          'limit of this server. Ask for fewer fields or fewer items.';

  final String message;
}

typedef ResolveField = Object? Function(FieldCall call);

/// Returns the object type name of [value], found at a field of [type].
typedef ResolveType = String? Function(SchemaType type, Object? value);

/// A response without transport details. [data] is only meaningful when
/// [hasData] is true: requests that never ran have no `data` at all.
class ExecutionResult {
  ExecutionResult({this.data, this.errors = const [], this.hasData = true});

  ExecutionResult.failed(this.errors) : data = null, hasData = false;

  final Map<String, Object?>? data;
  final List<GraphQLError> errors;
  final bool hasData;

  Map<String, Object?> toJson() => {
    if (errors.isNotEmpty) 'errors': [for (final e in errors) errorToJson(e)],
    if (hasData) 'data': data,
  };
}

/// Runs one operation of a checked document.
ExecutionResult execute({
  required Schema schema,
  required CheckedDocument document,
  required ResolveField resolve,
  required ResolveType resolveType,
  String? operationName,
  Map<String, Object?> variables = const {},
  Object? root,
  int maxFields = 1 << 31,
  int maxBytes = 1 << 62,
}) {
  if (document.errors.isNotEmpty) {
    return ExecutionResult.failed(document.errors);
  }
  final OperationDefinitionNode operation;
  try {
    operation = selectOperation(document, operationName);
  } on FieldFailure catch (e) {
    return ExecutionResult.failed([GraphQLError(message: e.message)]);
  }
  final values = InputValues(schema);
  final (coerced, errors) = coerceVariables(values, operation, variables);
  if (errors.isNotEmpty) return ExecutionResult.failed(errors);
  return _Execution(
    schema,
    document,
    operation,
    coerced,
    values,
    resolve,
    resolveType,
    maxFields,
    maxBytes,
  ).run(root);
}

/// The operation to run. Throws [FieldFailure] when the choice is not clear.
OperationDefinitionNode selectOperation(
  CheckedDocument document,
  String? operationName,
) {
  final operations = document.operations;
  if (operationName != null) {
    return operations.firstWhere(
      (o) => o.name?.value == operationName,
      orElse: () =>
          throw FieldFailure('Unknown operation named "$operationName".'),
    );
  }
  if (operations.isEmpty) {
    throw const FieldFailure('Must provide an operation.');
  }
  if (operations.length > 1) {
    throw const FieldFailure(
      'Must provide operation name if query contains multiple operations.',
    );
  }
  return operations.single;
}

/// Stops reading variables after this many errors, as `graphql-js` does.
const maxVariableErrors = 50;

class _TooManyErrors implements Exception {
  const _TooManyErrors();
}

(Map<String, Object?>, List<GraphQLError>) coerceVariables(
  InputValues values,
  OperationDefinitionNode operation,
  Map<String, Object?> inputs,
) {
  final coerced = <String, Object?>{};
  final errors = <GraphQLError>[];
  try {
    _coerceVariables(values, operation, inputs, coerced, errors);
  } on _TooManyErrors {
    errors.add(
      const GraphQLError(
        message:
            'Too many errors processing variables, error limit reached. '
            'Execution aborted.',
      ),
    );
  }
  return (coerced, errors);
}

void _coerceVariables(
  InputValues values,
  OperationDefinitionNode operation,
  Map<String, Object?> inputs,
  Map<String, Object?> coerced,
  List<GraphQLError> errors,
) {
  for (final definition in operation.variableDefinitions) {
    final name = definition.variable.name.value;
    final type = readTypeNode(definition.type);
    void fail(String message) {
      if (errors.length >= maxVariableErrors) throw const _TooManyErrors();
      errors.add(
        GraphQLError(
          message: message,
          locations: locate([definition.variable.name], back: 1),
        ),
      );
    }

    if (!inputs.containsKey(name)) {
      final defaultValue = definition.defaultValue?.value;
      if (defaultValue != null) {
        coerced[name] = values.fromLiteral(
          defaultValue,
          type,
          const {},
          (_, _) {},
        );
      } else if (type is NonNullRef) {
        fail(
          'Variable "\$$name" has invalid value: Expected a value of non-null '
          'type "$type" to be provided.',
        );
      }
      continue;
    }
    final value = values.fromJson(
      inputs[name],
      type,
      (message, path) => fail(
        'Variable "\$$name" has invalid value${_printPath(path)}: $message',
      ),
    );
    if (!identical(value, invalid)) coerced[name] = value;
  }
}

String _printPath(List<Object> path) => path.isEmpty
    ? ''
    : ' at ${path.map((key) => key is int ? '[$key]' : '.$key').join()}';

class _Path {
  _Path(this.previous, this.key);

  final _Path? previous;
  final Object key;

  List<Object> toList() {
    final keys = Queue<Object>();
    for (_Path? path = this; path != null; path = path.previous) {
      keys.addFirst(path.key);
    }
    return keys.toList();
  }
}

/// Carries an error up to the nearest nullable field.
class _Propagate implements Exception {
  _Propagate(this.error);

  final GraphQLError error;
}

class _Execution {
  _Execution(
    this.schema,
    this.document,
    this.operation,
    this.variables,
    this.values,
    this.resolve,
    this.resolveType,
    this.maxFields,
    this.maxBytes,
  );

  final Schema schema;
  final CheckedDocument document;
  final OperationDefinitionNode operation;
  final Map<String, Object?> variables;
  final InputValues values;
  final ResolveField resolve;
  final ResolveType resolveType;
  final int maxFields;
  final int maxBytes;

  final List<GraphQLError> errors = [];
  static const maxIntrospected = 1000000;
  static const _maxMessage = 2000;

  int _fields = 0;
  int _introspected = 0;
  int _bytes = 0;

  /// Arguments do not change between the items of a list, so each node is
  /// read once. Holds the values, or the [FieldFailure] they gave.
  final Map<List<ArgumentNode>, Object> _argumentsOf = Map.identity();

  /// Selections below the same nodes are the same for every item of a list.
  final Map<List<FieldNode>, Map<String, Map<String, List<FieldNode>>>>
  _subfields = Map.identity();

  ExecutionResult run(Object? root) {
    final rootType = switch (operation.type) {
      OperationType.query => schema.queryType,
      OperationType.mutation => schema.mutationType!,
      OperationType.subscription => schema.subscriptionType!,
    };
    try {
      final fields = <String, List<FieldNode>>{};
      _collect(rootType, operation.selectionSet, fields, {});
      final data = _executeFields(rootType, root, null, fields);
      return ExecutionResult(data: data, errors: errors);
    } on _Propagate catch (e) {
      return ExecutionResult(errors: [...errors, e.error]);
    } on FieldFailure catch (e) {
      return ExecutionResult(errors: [GraphQLError(message: e.message)]);
    } on TooExpensive catch (e) {
      return ExecutionResult.failed([GraphQLError(message: e.message)]);
    }
  }

  void _collect(
    SchemaType type,
    SelectionSetNode set,
    Map<String, List<FieldNode>> fields,
    Set<String> visited,
  ) {
    for (final selection in set.selections) {
      switch (selection) {
        case FieldNode():
          if (!_included(selection.directives)) continue;
          fields
              .putIfAbsent((selection.alias ?? selection.name).value, () => [])
              .add(selection);
        case InlineFragmentNode(:final typeCondition, :final selectionSet):
          if (!_included(selection.directives)) continue;
          if (typeCondition != null && !_applies(typeCondition, type)) continue;
          _collect(type, selectionSet, fields, visited);
        case FragmentSpreadNode(:final name):
          if (visited.contains(name.value) ||
              !_included(selection.directives)) {
            continue;
          }
          final fragment = document.fragments[name.value]!;
          if (!_applies(fragment.typeCondition, type)) continue;
          visited.add(name.value);
          _collect(type, fragment.selectionSet, fields, visited);
      }
    }
  }

  bool _applies(TypeConditionNode condition, SchemaType type) =>
      schema.isPossible(schema.types[condition.on.name.value]!, type.name);

  bool _included(List<DirectiveNode> directives) {
    for (final node in directives) {
      final name = node.name.value;
      if (name != 'skip' && name != 'include') continue;
      final args = _arguments(
        node.arguments,
        schema.directives[name]!.args,
        '@$name',
      );
      if (args['if'] == (name == 'skip')) return false;
    }
    return true;
  }

  Map<String, Object?> _arguments(
    List<ArgumentNode> nodes,
    Map<String, InputDef> definitions,
    String owner,
  ) {
    if (definitions.isEmpty) return const {};
    final known = _argumentsOf[nodes] ??= () {
      try {
        return _readArguments(nodes, definitions, owner);
      } on FieldFailure catch (e) {
        return e;
      }
    }();
    if (known is FieldFailure) throw known;
    return known as Map<String, Object?>;
  }

  Map<String, Object?> _readArguments(
    List<ArgumentNode> nodes,
    Map<String, InputDef> definitions,
    String owner,
  ) {
    final args = <String, Object?>{};
    for (final definition in definitions.values) {
      final name = definition.name;
      final node = nodes.where((n) => n.name.value == name).firstOrNull?.value;
      final missing =
          node == null ||
          (node is VariableNode && !variables.containsKey(node.name.value));
      if (missing && !(node != null && definition.isRequired)) {
        if (definition.defaultValue != null) {
          args[name] = values.defaultOf(definition);
        }
        continue;
      }
      args[name] = values.fromLiteral(
        node,
        definition.type,
        variables,
        (message, path) => throw FieldFailure(
          'Argument "$owner($name:)" has invalid value${_printPath(path)}: '
          '$message',
        ),
      );
    }
    return args;
  }

  Map<String, Object?> _executeFields(
    SchemaType type,
    Object? source,
    _Path? path,
    Map<String, List<FieldNode>> fields,
  ) {
    final result = <String, Object?>{};
    _spend(2);
    for (final MapEntry(:key, value: nodes) in fields.entries) {
      // A key is an alias, which the answer repeats for every object.
      _spend(key.length + 4);
      result[key] = _executeField(type, source, nodes, _Path(path, key));
    }
    return result;
  }

  Object? _executeField(
    SchemaType type,
    Object? source,
    List<FieldNode> nodes,
    _Path path,
  ) {
    final node = nodes.first;
    final name = node.name.value;
    if (type.name.startsWith('__')) {
      // Reading a large schema takes many fields, so it has its own limit.
      if (++_introspected > maxIntrospected) {
        throw TooExpensive.fields(maxIntrospected);
      }
    } else if (++_fields > maxFields) {
      throw TooExpensive.fields(maxFields);
    }
    if (name == '__typename') {
      _spend(type.name.length + 2);
      return type.name;
    }
    final field = schema.fieldOf(type, name)!;
    try {
      final args = _arguments(node.arguments, field.args, '$type.$name');
      final Object? value;
      if (type.name.startsWith('__') || name.startsWith('__')) {
        value = resolveIntrospection(schema, type, source, name, args);
      } else {
        value = resolve(
          FieldCall._(
            schema,
            operation,
            type,
            source,
            field,
            args,
            path,
            nodes,
            this,
          ),
        );
      }
      return _complete(field.type, type, field, nodes, path, value);
    } on TooExpensive {
      rethrow;
    } on Object catch (e) {
      return _fail(e, field.type, nodes, path);
    }
  }

  /// Records the error when [type] can be null, and passes it on when not.
  Null _fail(Object e, TypeRef type, List<FieldNode> nodes, _Path path) {
    final GraphQLError error;
    if (e is _Propagate) {
      error = e.error;
    } else {
      final message = e is FieldFailure || e is OutputError
          ? '$e'
          : 'Unexpected error: $e';
      // The path repeats the aliases above the field, and every node of the
      // field adds a location.
      var size = message.length + 100 + nodes.length * 30;
      for (_Path? at = path; at != null; at = at.previous) {
        size += switch (at.key) {
          final String key => key.length + 3,
          _ => 8,
        };
      }
      _spend(size);
      error = GraphQLError(
        message: message.length > _maxMessage
            ? '${message.substring(0, _maxMessage)}...'
            : message,
        locations: locate([for (final n in nodes) n.alias ?? n.name]),
        path: path.toList(),
        extensions: e is FieldFailure ? e.extensions : null,
      );
    }
    if (type.isNonNull) throw _Propagate(error);
    errors.add(error);
    return null;
  }

  Object? _complete(
    TypeRef type,
    SchemaType parent,
    FieldDef field,
    List<FieldNode> nodes,
    _Path path,
    Object? value,
  ) {
    if (type is NonNullRef) {
      final completed = _complete(type.of, parent, field, nodes, path, value);
      if (completed == null) {
        throw FieldFailure(
          'Cannot return null for non-nullable field $parent.${field.name}.',
        );
      }
      return completed;
    }
    if (value == null) {
      _spend(4);
      return null;
    }
    if (type is ListRef) {
      if (value is! Iterable) {
        throw FieldFailure(
          'Expected Iterable, but did not find one for field '
          '"$parent.${field.name}".',
        );
      }
      final items = <Object?>[];
      _spend(2);
      for (final item in value) {
        _spend(1);
        final itemPath = _Path(path, items.length);
        try {
          items.add(
            _complete(type.of, parent, field, nodes, itemPath, item),
          );
        } on TooExpensive {
          rethrow;
        } on Object catch (e) {
          items.add(_fail(e, type.of, nodes, itemPath));
        }
      }
      return items;
    }

    var named = schema.types[type.named]!;
    if (named.isLeaf) {
      final leaf = coerceOutput(named, value);
      _spend(switch (leaf) {
        String() => leaf.length + 2,
        num() || bool() => 8,
        _ => _sizeOf(leaf),
      });
      return leaf;
    }
    if (named.isAbstract) named = _runtimeType(named, parent, field, value);
    final fields = _subfields.putIfAbsent(nodes, () => {}).putIfAbsent(
      named.name,
      () {
        final fields = <String, List<FieldNode>>{};
        final visited = <String>{};
        for (final node in nodes) {
          if (node.selectionSet case final set?) {
            _collect(named, set, fields, visited);
          }
        }
        return fields;
      },
    );
    return _executeFields(named, value, path, fields);
  }

  /// Counts the size of the answer, which can repeat a large value many times.
  void _spend(int bytes) {
    _bytes += bytes;
    if (_bytes > maxBytes) throw TooExpensive.bytes(maxBytes);
  }

  /// The size of a value of a custom scalar, which can be a map or a list.
  static int _sizeOf(Object value) {
    try {
      return jsonEncode(value).length;
      // ignore: avoid_catching_errors, it is how jsonEncode reports bad input
    } on JsonUnsupportedObjectError {
      // The server reports it when it encodes the answer.
      return 8;
    }
  }

  SchemaType _runtimeType(
    SchemaType type,
    SchemaType parent,
    FieldDef field,
    Object value,
  ) {
    final name = resolveType(type, value);
    if (name == null) {
      throw FieldFailure(
        'Abstract type "$type" must resolve to an Object type at runtime for '
        'field "$parent.${field.name}". Add a "__typename" to the value '
        '${inspect(value)}.',
      );
    }
    final runtime = schema.types[name];
    if (runtime == null) {
      throw FieldFailure(
        'Abstract type "$type" was resolved to a type "$name" that does not '
        'exist inside the schema.',
      );
    }
    if (runtime.kind != TypeKind.object) {
      throw FieldFailure(
        'Abstract type "$type" was resolved to a non-object type "$name".',
      );
    }
    if (!schema.isPossible(type, name)) {
      throw FieldFailure(
        'Runtime Object type "$name" is not a possible type for "$type".',
      );
    }
    return runtime;
  }
}
