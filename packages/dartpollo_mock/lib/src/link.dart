import 'dart:async';
import 'dart:convert';

import 'package:gql/ast.dart';
import 'package:gql_exec/gql_exec.dart';
import 'package:gql_link/gql_link.dart';

import 'api.dart';
import 'data/hash.dart';
import 'data/objects.dart';
import 'data/store.dart';
import 'engine/document.dart';
import 'engine/execute.dart';
import 'engine/schema.dart';
import 'file.dart';
import 'settings.dart';
import 'settings_check.dart';

/// Thrown when a [MockFailure.timeout] ends without an answer.
class MockTimeoutException extends LinkException {
  const MockTimeoutException(this.after) : super(null, null);

  final Duration after;

  @override
  String toString() =>
      'MockTimeoutException: no answer after ${after.inMilliseconds} ms';
}

/// One operation that was sent.
class MockRequest {
  MockRequest({
    required this.time,
    required this.operationName,
    required this.type,
    required this.fields,
    required this.variables,
    required this.status,
    required this.errorCount,
    required this.errors,
    required this.failures,
    required this.duration,
  });

  final DateTime time;

  /// The name of the operation, or null if it has none.
  final String? operationName;

  /// `query`, `mutation` or `subscription`. Null if it could not be read.
  final String? type;

  /// The names of the fields at the top of the operation.
  final List<String> fields;

  /// The variables, or null when they are not kept.
  final Map<String, Object?>? variables;

  /// The HTTP status. 0 means that there was no answer.
  final int status;

  /// How many errors the answer has.
  final int errorCount;

  /// The messages of the errors, or empty when variables are not kept.
  final List<String> errors;

  /// What [MockFailure]s did to it.
  final List<String> failures;

  final Duration duration;

  @override
  String toString() =>
      '${type ?? 'invalid'} ${operationName ?? '(${fields.join(', ')})'}';
}

/// The answer to one operation, before it is sent.
class MockReply {
  const MockReply(this.status, this.result);

  /// The HTTP status. 0 means that there is no answer.
  final int status;

  final ExecutionResult result;
}

/// Answers operations without a network.
///
/// Use it as the link of a client. Every link has its own data, so tests do
/// not see the changes of other tests.
class MockLink extends Link {
  MockLink(
    MockApi api, {
    this.keepVariables = true,
    this.keepRequests = 1000,
    MockStore? store,
    List<MockFailure>? failures,
  }) : _api = api,
       store = store ?? MockStore(api.settings.limits),
       failures = failures ?? [...api.settings.failures];

  static const _maxKeptVariables = 100000;
  static const _keptErrors = 20;
  static const _keptFields = 20;

  /// Marks the place of a file while the variables are JSON.
  static const _fileKey = '\u0000file';

  MockApi _api;
  MockApi get api => _api;

  /// The changes made by mutations and by [update], [create] and [delete].
  final MockStore store;

  /// Whether [requests] show variables and error messages, which can repeat
  /// the values of variables.
  final bool keepVariables;

  /// How many [requests] are kept.
  final int keepRequests;

  /// The failures that are used now. Starts with the ones in the settings.
  final List<MockFailure> failures;

  /// The operations that were sent, oldest first.
  final List<MockRequest> requests = [];

  final Map<MockFailure, int> _uses = Map.identity();

  /// Adds a failure.
  ///
  /// ```dart
  /// mock.fail(const MockFailure(field: 'User.email', error: 'No access'));
  /// ```
  void fail(MockFailure failure) {
    final problems = [
      ...failure.problems,
      ...checkFailure(failure, _api.schema),
    ];
    if (problems.isNotEmpty) throw MockSettingsException(problems);
    failures.add(failure);
  }

  /// The operations named [operationName] that were sent.
  List<MockRequest> requestsOf(String operationName) => [
    for (final request in requests)
      if (request.operationName == operationName) request,
  ];

  // --- Data ------------------------------------------------------------------

  Objects get _objects => Objects(_api.model, store);

  SchemaType _entity(String name) {
    final type = _api.schema.types[name];
    if (type == null || !_api.model.isEntity(type)) {
      throw ArgumentError.value(
        name,
        'type',
        'is not an object type with an ID',
      );
    }
    return type;
  }

  /// The IDs of all objects of [type], new ones first.
  List<String> ids(String type) => [
    for (final object in _objects.all(_entity(type))) object.id,
  ];

  /// The plain values of one object, or null if it does not exist. Fields that
  /// return other objects have the ID of the object.
  Map<String, Object?>? read(String type, String id) {
    final objects = _objects;
    final object = objects.find(_entity(type), id);
    if (object == null) return null;
    return {
      for (final field in object.type.fields.values)
        if (field.args.values.every((a) => !a.isRequired) &&
            _api.model.shapeOf(field)?.element.isComposite != true)
          field.name: _plain(objects, object, field),
    };
  }

  Object? _plain(Objects objects, MockObject object, FieldDef field) {
    try {
      final value = objects.read(object, field);
      return value is MockObject
          ? (_api.model.isEntity(value.type) ? value.id : null)
          : value;
    } on FieldFailure {
      return null;
    }
  }

  /// Changes fields of one object.
  void update(String type, String id, Map<String, Object?> values) {
    final target = _entity(type);
    _checkValues(target, values);
    if (_objects.find(target, id) == null) {
      throw ArgumentError.value(id, 'id', '$type was deleted');
    }
    store.put(type, id, {...values}..remove(_api.model.keyOf(target)!.name));
  }

  /// Adds an object and returns its ID.
  String create(String type, [Map<String, Object?> values = const {}]) {
    final target = _entity(type);
    _checkValues(target, values);
    final key = _api.model.keyOf(target)!.name;
    final id = '${values[key] ?? _api.mutations.freeId(store, target)}';
    store.put(type, id, {...values}..remove(key), create: true);
    return id;
  }

  void delete(String type, String id) {
    _entity(type);
    store.delete(type, id);
  }

  /// Goes back to the generated data. Failures and requests stay.
  void resetData() => store.clear();

  /// Goes back to the start: data, failures and requests.
  void reset() {
    resetData();
    requests.clear();
    useFailures(_api.settings.failures);
  }

  void useFailures(List<MockFailure> next) {
    failures
      ..clear()
      ..addAll(next);
    _uses.clear();
  }

  void _checkValues(SchemaType type, Map<String, Object?> values) {
    final problems = checkValues(_api.schema, type, values, type.name);
    if (problems.isNotEmpty) {
      throw MockSettingsException([for (final (_, text) in problems) text]);
    }
  }

  /// Continues with another schema or other settings, and keeps the changes.
  void useApi(MockApi api) {
    if (!identical(api.settings, _api.settings)) {
      useFailures(api.settings.failures);
    }
    _api = api;
  }

  // --- Answering -------------------------------------------------------------

  @override
  Stream<Response> request(Request request, [NextLink? forward]) async* {
    final Map<String, Object?> variables;
    final files = <MockFile>[];
    try {
      // The same conversion as in a real request, also for custom classes.
      final json = jsonEncode(
        request.variables,
        toEncodable: (dynamic object) {
          final file = MockFile.of(object);
          // ignore: avoid_dynamic_calls, jsonEncode does the same
          if (file == null) return object.toJson();
          files.add(file);
          return {_fileKey: files.length - 1};
        },
      );
      variables =
          jsonDecode(
                json,
                reviver: files.isEmpty
                    ? null
                    : (_, value) => value is Map && value.containsKey(_fileKey)
                          ? files[value[_fileKey] as int]
                          : value,
              )
              as Map<String, Object?>;
      // ignore: avoid_catching_errors, it is how jsonEncode reports bad input
    } on JsonUnsupportedObjectError catch (e, stack) {
      throw RequestFormatException(
        request: request,
        originalException: e,
        originalStackTrace: stack,
      );
    }
    final started = Stopwatch()..start();
    final reply = await answer(
      _api.check(request.operation.document),
      operationName: request.operation.operationName,
      variables: variables,
    );
    final body =
        jsonDecode(jsonEncode(reply.result.toJson())) as Map<String, Object?>;
    final response = Response(
      data: body['data'] as Map<String, Object?>?,
      errors: reply.result.errors.isEmpty ? null : reply.result.errors,
      response: body,
      context: request.context,
    );
    if (reply.status == 0) throw MockTimeoutException(started.elapsed);
    if (reply.status >= 300) {
      throw ServerException(
        parsedResponse: response,
        statusCode: reply.status,
        originalException: 'HTTP ${reply.status}',
      );
    }
    yield response;
  }

  /// Answers one operation, after the delays that failures ask for.
  Future<MockReply> answer(
    CheckedDocument document, {
    String? operationName,
    Map<String, Object?> variables = const {},
    bool onlyQueries = false,
  }) async {
    final watch = Stopwatch()..start();
    final call = _Answer(
      this,
      document,
      operationName,
      variables,
      onlyQueries: onlyQueries,
    );
    final reply = call.run();
    if (call.delay > Duration.zero) await Future<void>.delayed(call.delay);
    final operation = call.operation;
    requests.add(
      MockRequest(
        time: DateTime.now(),
        operationName: operation?.name?.value ?? operationName,
        type: operation?.type.name,
        // An operation can have thousands of fields, and 200 requests are
        // kept.
        fields: {
          for (final node
              in operation?.selectionSet.selections ?? const <SelectionNode>[])
            if (node is FieldNode) node.name.value,
        }.take(_keptFields).toList(),
        variables: keepVariables ? _kept(variables) : null,
        status: reply.status,
        errorCount: reply.result.errors.length,
        errors: [
          if (keepVariables)
            for (final error in reply.result.errors.take(_keptErrors))
              error.message,
        ],
        failures: call.applied.toList(),
        duration: watch.elapsed,
      ),
    );
    if (requests.length > keepRequests) {
      requests.removeRange(0, requests.length - keepRequests);
    }
    return reply;
  }

  static Map<String, Object?> _kept(Map<String, Object?> variables) =>
      jsonEncode(variables).length > _maxKeptVariables
      ? {'(too large to keep)': null}
      : variables;

  /// The number of requests [failure] was checked for, which decides by chance.
  int _use(MockFailure failure) =>
      _uses.update(failure, (n) => n + 1, ifAbsent: () => 1);
}

/// The work for one operation. It runs at once, without waiting in between, so
/// that operations cannot see half of the changes of another one.
class _Answer {
  _Answer(
    this.link,
    this.document,
    this.operationName,
    this.variables, {
    required this.onlyQueries,
  });

  final MockLink link;
  final CheckedDocument document;
  final String? operationName;
  final Map<String, Object?> variables;
  final bool onlyQueries;

  OperationDefinitionNode? operation;
  Duration delay = Duration.zero;

  /// What failures did, in words.
  final Set<String> applied = {};

  MockApi get api => link.api;

  final List<(MockFailure, int)> _onFields = [];
  bool _allEmpty = false;
  bool _allNull = false;

  MockReply _refuse(String message, {int status = 200}) => MockReply(
    status,
    ExecutionResult.failed([GraphQLError(message: message)]),
  );

  MockReply run() {
    if (document.errors.isNotEmpty) {
      return MockReply(200, ExecutionResult.failed(document.errors));
    }
    final OperationDefinitionNode operation;
    try {
      operation = selectOperation(document, operationName);
    } on FieldFailure catch (e) {
      return _refuse(e.message);
    }
    this.operation = operation;
    if (operation.type == OperationType.subscription) {
      return _refuse(
        'Subscriptions are not supported by this mock server. Use a query, '
        'and change its result with a mutation or a fixed value.',
      );
    }
    if (onlyQueries && operation.type != OperationType.query) {
      return _refuse('Send mutations with POST.', status: 405);
    }
    final limits = api.settings.limits;
    final depth = document.depthOf(operation.selectionSet);
    if (depth > limits.depth) {
      return _refuse(
        'This operation is $depth levels deep. The limit of this server is '
        '${limits.depth}.',
      );
    }

    final extra = <GraphQLError>[];
    MockReply? instead;
    for (final failure in link.failures) {
      if (!failure.enabled) continue;
      if (failure.operation != null &&
          failure.operation != operation.name?.value) {
        continue;
      }
      final use = link._use(failure);
      if (failure.field != null) {
        _onFields.add((failure, use));
        continue;
      }
      if (!_happens(failure, use)) continue;
      _note(failure);
      _allEmpty |= failure.empty;
      _allNull |= failure.isNull;
      if (failure.timeout case final timeout?) {
        delay += timeout;
        return MockReply(0, ExecutionResult());
      }
      if (failure.status case final status?) {
        instead ??= _refuse(
          'HTTP $status from a failure of the mock server.',
          status: status,
        );
      }
      if (failure.error case final message?) {
        final error = GraphQLError(
          message: message,
          extensions: _extensions(failure),
        );
        if (failure.partial) {
          extra.add(error);
        } else {
          instead ??= MockReply(200, ExecutionResult(errors: [error]));
        }
      }
    }
    if (instead != null) return instead;

    final objects = Objects(api.model, link.store);
    final fixed = api.settings.operations[operation.name?.value];
    final result = execute(
      schema: api.schema,
      document: document,
      operationName: operationName,
      variables: variables,
      root: objects.rootOf(
        operation.type == OperationType.mutation
            ? api.schema.mutationType!
            : api.schema.queryType,
        fixed: fixed ?? const {},
      ),
      resolve: (call) => _resolve(call, objects),
      resolveType: (_, value) => objects.typeOf(value),
      maxFields: limits.fields,
      maxBytes: limits.responseBytes,
    );
    return MockReply(
      200,
      extra.isEmpty
          ? result
          : ExecutionResult(
              data: result.data,
              errors: [...result.errors, ...extra],
              hasData: result.hasData,
            ),
    );
  }

  Object? _resolve(FieldCall call, Objects objects) {
    for (final (failure, use) in _onFields) {
      if (!_matches(failure.field!, call)) continue;
      if (!_happens(failure, use, call.path)) continue;
      _note(failure);
      if (failure.error case final message?) {
        throw FieldFailure(message, extensions: _extensions(failure));
      }
      if (failure.isNull) return null;
      if (failure.empty) {
        final empty = objects.emptyList(call.source, call.field);
        if (empty != null) return empty;
      }
    }
    if (_allNull && call.isRoot) return null;
    if (_allEmpty) {
      final empty = objects.emptyList(call.source, call.field);
      if (empty != null) return empty;
    }
    if (call.isRoot && call.operation.type == OperationType.mutation) {
      return api.mutations.run(
        objects,
        call.source! as MockObject,
        call.field,
        call.args,
        remember: api.settings.keepsChanges,
        responseKey: call.responseKey,
      );
    }
    return objects.resolve(call);
  }

  bool _matches(String target, FieldCall call) {
    final dot = target.indexOf('.');
    if (target.substring(dot + 1) != call.field.name) return false;
    if (dot < 0) return true;
    final type = target.substring(0, dot);
    return type == call.parentType.name ||
        call.parentType.interfaces.contains(type);
  }

  /// Whether a failure with a chance happens this time. The same requests in
  /// the same order always give the same answer.
  bool _happens(MockFailure failure, int use, [List<Object> path = const []]) {
    if (failure.chance >= 1) return true;
    var seed = mix(api.settings.seed, use);
    seed = mixText(seed, '${failure.operation}/${failure.field}');
    seed = mixText(seed, path.join('/'));
    return Draw(seed).chance(failure.chance);
  }

  void _note(MockFailure failure) {
    applied.add(failure.name ?? '${failure.target}: ${failure.effect}');
    // Fields are read at the same time, so the longest delay counts.
    if (failure.delay > delay) delay = failure.delay;
  }

  static Map<String, Object?>? _extensions(MockFailure failure) =>
      failure.code == null ? null : {'code': failure.code};
}
