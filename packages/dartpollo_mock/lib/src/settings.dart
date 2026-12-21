import 'package:source_span/source_span.dart';

import 'data/value.dart';
import 'engine/schema.dart';
import 'settings_yaml.dart';

export 'data/value.dart' show MockField, MockValue;

/// Settings that cannot be used, with every problem that was found.
class MockSettingsException implements Exception {
  const MockSettingsException(this.problems);

  final List<String> problems;

  @override
  String toString() => problems.join('\n');
}

/// Everything that can be configured. A YAML file and Dart code use the same
/// names for the same options.
class MockSettings {
  const MockSettings({
    this.seed = 1,
    this.now,
    this.nullChance = 0,
    this.remember = true,
    this.scalars = const {},
    this.types = const {},
    this.operations = const {},
    this.mutations = const {},
    this.failures = const [],
    this.limits = const MockLimits(),
    this.server = const MockServerSettings(),
    this.spans = const {},
  });

  /// Reads the YAML in [source]. [name] is the file name shown in messages.
  ///
  /// Throws a [MockSettingsException] that lists every problem.
  factory MockSettings.fromYaml(
    String source, {
    String name = 'dartpollo_mock.yaml',
  }) => readSettingsYaml(source, name);

  /// The same seed always gives the same data.
  final int seed;

  /// The moment dates are generated around. Defaults to 1 January 2026, so
  /// data does not change from day to day.
  final DateTime? now;

  /// The share of nullable fields that are null, from 0 to 1.
  final double nullChance;

  /// Whether mutations change later results.
  final bool remember;

  /// A value or [MockValue] for each custom scalar.
  final Map<String, Object?> scalars;

  final Map<String, MockType> types;

  /// Fixed data by operation name, in the shape of the response.
  final Map<String, Map<String, Object?>> operations;

  /// How mutations change the data, when their name does not say it.
  final Map<String, MockMutation> mutations;

  final List<MockFailure> failures;
  final MockLimits limits;
  final MockServerSettings server;

  /// Where each setting was written, by its path. Used in messages.
  final Map<String, SourceSpan> spans;

  DateTime get today => now?.toUtc() ?? DateTime.utc(2026);

  MockSettings copyWith({
    int? seed,
    List<MockFailure>? failures,
    MockLimits? limits,
    MockServerSettings? server,
  }) => MockSettings(
    seed: seed ?? this.seed,
    now: now,
    nullChance: nullChance,
    remember: remember,
    scalars: scalars,
    types: types,
    operations: operations,
    mutations: mutations,
    failures: failures ?? this.failures,
    limits: limits ?? this.limits,
    server: server ?? this.server,
    spans: spans,
  );
}

/// Settings for one object type, interface or union.
class MockType {
  const MockType({
    this.count,
    this.key,
    this.members = const [],
    this.fields = const {},
    this.records = const [],
  });

  /// How many objects of this type exist.
  final int? count;

  /// The field that identifies an object. Found from the name `id` if unset.
  final String? key;

  /// The object types to use for an interface or union. All if empty.
  final List<String> members;

  /// A value or [MockValue] by field name.
  final Map<String, Object?> fields;

  /// Objects with fixed values. Include the ID to fix the values of one ID.
  final List<Map<String, Object?>> records;
}

enum MutationAction { create, update, delete, none }

/// How a mutation changes the data.
class MockMutation {
  const MockMutation(
    this.action, {
    this.type,
    this.id,
    this.set = const {},
  });

  final MutationAction action;

  /// The type that is changed.
  final String? type;

  /// The argument that holds the ID, such as `postId` or `input.id`.
  final String? id;

  /// Values to set in addition to the ones in the arguments.
  final Map<String, Object?> set;
}

/// Makes matching requests slow, wrong or empty.
///
/// Without [operation] and [field] it matches every request.
class MockFailure {
  const MockFailure({
    this.name,
    this.operation,
    this.field,
    this.delay = Duration.zero,
    this.error,
    this.code,
    this.status,
    this.partial = false,
    this.empty = false,
    this.isNull = false,
    this.timeout,
    this.chance = 1,
    this.enabled = true,
  });

  /// Shown on the control page. Defaults to a short description.
  final String? name;

  /// The operation name to match.
  final String? operation;

  /// The field to match, as `Type.field` or `field`.
  final String? field;

  /// How long the answer takes. Can be combined with everything else.
  final Duration delay;

  /// The message of a GraphQL error. On a field it only removes that field, so
  /// the response has data and errors.
  final String? error;

  /// The value of `extensions.code` for [error].
  final String? code;

  /// An HTTP status to answer with, such as 503. Not for a [field].
  final int? status;

  /// Whether to return the data next to [error]. Only for a whole operation.
  final bool partial;

  /// Whether lists are empty.
  final bool empty;

  /// Whether the value is null. In YAML: `null: true`.
  final bool isNull;

  /// How long to wait before giving up without an answer.
  final Duration? timeout;

  /// The share of requests this happens to, from 0 to 1. Which ones follows
  /// the seed, so a test gets the same result every time.
  final double chance;

  /// Whether it is switched on. The control page can switch it.
  final bool enabled;

  MockFailure copyWith({bool? enabled}) => MockFailure(
    name: name,
    operation: operation,
    field: field,
    delay: delay,
    error: error,
    code: code,
    status: status,
    partial: partial,
    empty: empty,
    isNull: isNull,
    timeout: timeout,
    chance: chance,
    enabled: enabled ?? this.enabled,
  );

  /// What happens, in words.
  String get effect => [
    if (delay > Duration.zero) 'wait ${delay.inMilliseconds} ms',
    if (timeout case final timeout?)
      'no answer after ${timeout.inMilliseconds} ms',
    if (status != null) 'HTTP $status',
    if (error != null) 'error "$error"${partial ? ' with data' : ''}',
    if (empty) 'empty lists',
    if (isNull) 'null',
  ].join(', ');

  /// Where it happens, in words.
  String get target => [
    if (field != null) field! else if (operation == null) 'every operation',
    if (operation != null)
      field == null ? 'operation $operation' : 'in operation $operation',
  ].join(' ');

  /// Why this failure cannot work, or an empty list.
  List<String> get problems {
    final effects = [
      if (error != null) 'error',
      if (status != null) 'status',
      if (empty) 'empty',
      if (isNull) 'null',
      if (timeout != null) 'timeout',
    ];
    return [
      if (effects.isEmpty && delay == Duration.zero)
        'A failure needs "delay", "error", "status", "empty", "null" or "timeout".',
      if (effects.length > 1)
        '"${effects.first}" and "${effects[1]}" cannot be combined. Write two failures.',
      if (field != null && status != null)
        '"status" works on a whole operation, so it cannot have a "field".',
      if (field != null && timeout != null)
        '"timeout" works on a whole operation, so it cannot have a "field".',
      if (field != null && partial)
        'An "error" on a "field" already returns the other data. Remove "partial".',
      if (partial && error == null) '"partial" needs an "error".',
      if (code != null && error == null) '"code" needs an "error".',
      if (delay.isNegative) '"delay" must not be negative.',
      if (timeout?.isNegative ?? false) '"timeout" must not be negative.',
      if (chance.isNaN || chance < 0 || chance > 1)
        '"chance" must be from 0 to 1.',
      if (status case final status? when status < 200 || status > 599)
        '"status" must be from 200 to 599.',
    ];
  }
}

/// Guards against honest mistakes, such as a huge file sent by accident.
class MockLimits {
  const MockLimits({this.requestBytes = 100000000, this.listLength = 1000});

  /// The largest request in bytes, files included.
  final int requestBytes;

  /// The most items one list returns.
  final int listLength;
}

/// Settings that only matter for the command and the HTTP server.
///
/// The server is a tool for development on this computer. Never put it on the
/// internet.
class MockServerSettings {
  const MockServerSettings({
    this.schema = const [],
    this.port,
    this.path = '/graphql',
    this.origins = const [],
    this.allowedHosts = const [],
    this.lan = false,
    this.stateFile,
    this.logVariables = false,
  });

  /// One or more SDL files, or one introspection JSON file.
  final List<String> schema;

  /// The port to listen on. Unset is 4000, or the next free port when 4000 is
  /// taken. 0 is any free port.
  final int? port;

  /// The path of the GraphQL address.
  final String path;

  /// More websites that may call the GraphQL address from a browser, such as
  /// `https://app.example.com`. Pages on `localhost`, `127.0.0.1` and `[::1]`
  /// always may, and with [lan] pages on the network addresses of this
  /// computer too. An entry without a scheme allows `http` and `https`, and
  /// one without a port allows every port. `*` allows all. The control page
  /// never allows other websites.
  final List<String> origins;

  /// More host names the server answers to, such as a name in `/etc/hosts`
  /// or of a development server that passes requests on. Only add names that
  /// this computer answers itself. A name with a leading dot, such as
  /// `.shop.test`, also allows every name under it. Names of this computer,
  /// such as `localhost`, are always allowed. `*` and empty names are
  /// refused.
  final List<String> allowedHosts;

  /// Whether phones and other computers on the same network can reach the
  /// GraphQL address. Off by default, so only this computer can. The control
  /// page always works only on this computer.
  final bool lan;

  /// Keeps remembered changes over restarts.
  final String? stateFile;

  /// Whether the request list shows variables. They can hold real tokens.
  final bool logVariables;

  MockServerSettings copyWith({
    List<String>? schema,
    int? port,
    List<String>? origins,
    List<String>? allowedHosts,
    bool? lan,
    String? stateFile,
  }) => MockServerSettings(
    schema: schema ?? this.schema,
    port: port ?? this.port,
    path: path,
    origins: origins ?? this.origins,
    allowedHosts: allowedHosts ?? this.allowedHosts,
    lan: lan ?? this.lan,
    stateFile: stateFile ?? this.stateFile,
    logVariables: logVariables,
  );
}

/// Describes the type of [type] for a message.
String describeKind(SchemaType type) => switch (type.kind) {
  TypeKind.scalar => 'a scalar',
  TypeKind.object => 'an object type',
  TypeKind.interface => 'an interface',
  TypeKind.union => 'a union',
  TypeKind.enumeration => 'an enum',
  TypeKind.inputObject => 'an input type',
};
