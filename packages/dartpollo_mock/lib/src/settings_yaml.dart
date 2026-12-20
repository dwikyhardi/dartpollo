import 'package:source_span/source_span.dart';
import 'package:yaml/yaml.dart';

import 'engine/schema.dart' show describeSpanError;
import 'engine/suggestions.dart';
import 'settings.dart';
import 'settings_check.dart';

/// See [MockSettings.fromYaml].
MockSettings readSettingsYaml(String source, String name) {
  final YamlNode root;
  try {
    root = loadYamlNode(source, sourceUrl: Uri(path: name));
  } on SourceSpanException catch (e) {
    throw MockSettingsException([describeSpanError(e, name)]);
  }
  final reader = _Reader();
  final settings = root is YamlScalar && root.value == null
      ? const MockSettings()
      : reader.settings(root);
  if (reader.problems.isNotEmpty) throw MockSettingsException(reader.problems);
  return settings;
}

const _rules = {r'$oneOf', r'$between', r'$pattern', r'$like'};

class _Reader {
  final List<String> problems = [];
  final Map<String, SourceSpan> spans = {};

  void _add(YamlNode at, String message) =>
      problems.add(describeProblem(at.span, message));

  /// The entries of a map with fixed keys.
  Map<String, YamlNode> _section(
    YamlNode node,
    Set<String> keys,
    List<Object> path, [
    String? owner,
  ]) {
    final entries = _map(node, path, owner ?? '"${path.lastOrNull}"');
    final known = <String, YamlNode>{};
    for (final MapEntry(:key, :value) in entries.entries) {
      if (keys.contains(key)) {
        // An empty entry, as in a starter file, means the default.
        if (value is! YamlScalar || value.value != null) known[key] = value;
        continue;
      }
      final where = owner ?? 'in "${path.join('.')}"';
      final span = spans[spanKey([...path, key])]!;
      problems.add(
        describeProblem(
          span,
          'Unknown setting "$key" $where.${didYouMean(suggest(key, keys))} '
          'Known settings: ${keys.join(', ')}.',
        ),
      );
    }
    return known;
  }

  /// The entries of a map with any keys. Remembers where each one is.
  Map<String, YamlNode> _map(YamlNode node, List<Object> path, String what) {
    if (node is! YamlMap) {
      if (node is! YamlScalar || node.value != null) {
        _add(node, 'Expected names with values for $what.');
      }
      return const {};
    }
    final entries = <String, YamlNode>{};
    for (final MapEntry(:key, :value) in node.nodes.entries) {
      final keyNode = key as YamlNode;
      final name = '${keyNode.value}';
      spans[spanKey([...path, name])] = keyNode.span;
      entries[name] = value;
    }
    return entries;
  }

  T? _scalar<T>(YamlNode? node, String expected) {
    if (node == null) return null;
    final value = node.value;
    if (value is T) return value;
    _add(node, 'Expected $expected, not "${_short(value)}".');
    return null;
  }

  String _short(Object? value) {
    final text = '$value';
    return text.length > 40 ? '${text.substring(0, 40)}...' : text;
  }

  int? _int(YamlNode? node) => _scalar<int>(node, 'a whole number');
  bool? _bool(YamlNode? node) => _scalar<bool>(node, 'true or false');
  double? _double(YamlNode? node) => _scalar<num>(node, 'a number')?.toDouble();

  String? _text(YamlNode? node) {
    if (node == null) return null;
    if (node is YamlScalar && node.value != null) return '${node.value}';
    _add(node, 'Expected text.');
    return null;
  }

  List<String>? _texts(YamlNode? node) {
    if (node == null) return null;
    if (node is! YamlList) return [?_text(node)];
    return [for (final item in node.nodes) ?_text(item)];
  }

  Duration? _duration(YamlNode? node) {
    if (node == null) return null;
    final value = node.value;
    if (value is num) {
      return Duration(microseconds: (value * 1000).round());
    }
    final match = RegExp(r'^(\d+(?:\.\d+)?)\s*(ms|s|m)$').firstMatch('$value');
    if (match == null) {
      _add(
        node,
        'Expected a time such as 500ms, 2s or 1m, not "${_short(value)}".',
      );
      return null;
    }
    final factor = switch (match[2]) {
      'ms' => 1000,
      's' => 1000000,
      _ => 60000000,
    };
    return Duration(microseconds: (double.parse(match[1]!) * factor).round());
  }

  Object? _value(YamlNode node, List<Object> path) {
    switch (node) {
      case YamlMap():
        final entries = _map(node, path, '"${path.lastOrNull}"');
        final name = entries.keys.firstOrNull;
        if (name != null && name.startsWith(r'$')) {
          return _rule(node, name, entries, path);
        }
        return {
          for (final MapEntry(:key, :value) in entries.entries)
            key: _value(value, [...path, key]),
        };
      case YamlList():
        return [
          for (final (index, item) in node.nodes.indexed)
            _value(item, [...path, index]),
        ];
      default:
        return node.value;
    }
  }

  Object? _rule(
    YamlNode node,
    String name,
    Map<String, YamlNode> entries,
    List<Object> path,
  ) {
    if (!_rules.contains(name)) {
      _add(
        node,
        'Unknown rule "$name".${didYouMean(suggest(name, _rules))} '
        'Known rules: ${_rules.join(', ')}.',
      );
      return null;
    }
    if (entries.length > 1) {
      _add(node, 'A rule has one key. Remove the keys next to "$name".');
      return null;
    }
    final value = _value(entries[name]!, [...path, name]);
    switch (name) {
      case r'$oneOf' when value is List<Object?>:
        return MockValue.oneOf(value);
      case r'$oneOf':
        _add(node, r'"$oneOf" needs a list, such as {$oneOf: [red, blue]}.');
      case r'$between':
        if (value case [final num min, final num max]) {
          return MockValue.between(min, max);
        }
        _add(
          node,
          r'"$between" needs two numbers, such as {$between: [1, 5]}.',
        );
      case r'$pattern' when value is String:
        return MockValue.pattern(value);
      case r'$like' when value is String:
        return MockValue.like(value);
      default:
        _add(node, '"$name" needs a text.');
    }
    return null;
  }

  Map<String, Object?> _values(YamlNode? node, List<Object> path) {
    if (node == null) return const {};
    return {
      for (final MapEntry(:key, :value) in _map(
        node,
        path,
        '"${path.lastOrNull}"',
      ).entries)
        key: _value(value, [...path, key]),
    };
  }

  MockSettings settings(YamlNode root) {
    final all = _section(
      root,
      const {
        'schema', 'seed', 'now', 'nullChance', 'remember', 'scalars', //
        'types', 'operations', 'mutations', 'failures', 'limits', 'server',
      },
      const [],
      'at the top of the file',
    );
    final now = all['now'];
    final moment = now == null ? null : DateTime.tryParse('${now.value}');
    if (now != null && moment == null) {
      _add(now, 'Expected a date such as 2026-01-31, not "${now.value}".');
    }
    final failures = all['failures'];
    if (failures != null && failures is! YamlList) {
      _add(failures, 'Expected a list. Start every failure with "- ".');
    }
    return MockSettings(
      seed: _int(all['seed']) ?? 1,
      now: moment == null
          ? null
          : DateTime.utc(
              moment.year,
              moment.month,
              moment.day,
              moment.hour,
              moment.minute,
              moment.second,
            ),
      nullChance: _double(all['nullChance']) ?? 0,
      remember: _bool(all['remember']) ?? true,
      scalars: _values(all['scalars'], ['scalars']),
      types: {
        for (final MapEntry(:key, :value) in _entries(all['types'], [
          'types',
        ]).entries)
          key: _type(value, ['types', key]),
      },
      operations: {
        for (final MapEntry(:key, :value) in _entries(all['operations'], [
          'operations',
        ]).entries)
          key: _values(value, ['operations', key]),
      },
      mutations: {
        for (final MapEntry(:key, :value) in _entries(all['mutations'], [
          'mutations',
        ]).entries)
          key: _mutation(value, ['mutations', key]),
      },
      failures: [
        if (failures is YamlList)
          for (final (index, node) in failures.nodes.indexed)
            _failure(node, ['failures', index]),
      ],
      limits: _limits(all['limits']),
      server: _server(all['server'], _texts(all['schema']) ?? const []),
      spans: spans,
    );
  }

  Map<String, YamlNode> _entries(YamlNode? node, List<Object> path) =>
      node == null ? const {} : _map(node, path, '"${path.last}"');

  MockType _type(YamlNode node, List<Object> path) {
    final all = _section(
      node,
      const {'count', 'key', 'members', 'fields', 'records'},
      path,
    );
    final records = all['records'];
    if (records != null && records is! YamlList) {
      _add(records, 'Expected a list. Start every record with "- ".');
    }
    return MockType(
      count: _int(all['count']),
      key: _text(all['key']),
      members: _texts(all['members']) ?? const [],
      fields: _values(all['fields'], [...path, 'fields']),
      records: [
        if (records is YamlList)
          for (final (index, record) in records.nodes.indexed)
            _values(record, [...path, 'records', index]),
      ],
    );
  }

  MockMutation _mutation(YamlNode node, List<Object> path) {
    final all = _section(node, const {'action', 'type', 'id', 'set'}, path);
    final name = _text(all['action']);
    final action = MutationAction.values.asNameMap()[name];
    if (action == null) {
      _add(
        all['action'] ?? node,
        'Set "action" to create, update, delete or none.',
      );
    }
    return MockMutation(
      action ?? MutationAction.none,
      type: _text(all['type']),
      id: _text(all['id']),
      set: _values(all['set'], [...path, 'set']),
    );
  }

  MockFailure _failure(YamlNode node, List<Object> path) {
    spans[spanKey(path)] = node.span;
    final all = _section(node, const {
      'name', 'operation', 'field', 'delay', 'error', 'code', 'status', //
      'partial', 'empty', 'null', 'timeout', 'chance', 'enabled',
    }, path);
    return MockFailure(
      name: _text(all['name']),
      operation: _text(all['operation']),
      field: _text(all['field']),
      delay: _duration(all['delay']) ?? Duration.zero,
      error: _text(all['error']),
      code: _text(all['code']),
      status: _int(all['status']),
      partial: _bool(all['partial']) ?? false,
      empty: _bool(all['empty']) ?? false,
      isNull: _bool(all['null']) ?? false,
      timeout: _duration(all['timeout']),
      chance: _double(all['chance']) ?? 1,
      enabled: _bool(all['enabled']) ?? true,
    );
  }

  MockLimits _limits(YamlNode? node) {
    const base = MockLimits();
    if (node == null) return base;
    final all = _section(
      node,
      const {
        'bodyBytes', 'uploadBytes', 'depth', 'fields', 'responseBytes', //
        'listLength',
        'storedObjects', 'storedBytes', 'requestsPerMinute', 'openRequests',
      },
      const ['limits'],
    );
    return MockLimits(
      bodyBytes: _int(all['bodyBytes']) ?? base.bodyBytes,
      uploadBytes: _int(all['uploadBytes']) ?? base.uploadBytes,
      depth: _int(all['depth']) ?? base.depth,
      fields: _int(all['fields']) ?? base.fields,
      responseBytes: _int(all['responseBytes']) ?? base.responseBytes,
      listLength: _int(all['listLength']) ?? base.listLength,
      storedObjects: _int(all['storedObjects']) ?? base.storedObjects,
      storedBytes: _int(all['storedBytes']) ?? base.storedBytes,
      requestsPerMinute: _int(all['requestsPerMinute']),
      openRequests: _int(all['openRequests']) ?? base.openRequests,
    );
  }

  MockServerSettings _server(YamlNode? node, List<String> schema) {
    const base = MockServerSettings();
    final all = node == null
        ? const <String, YamlNode>{}
        : _section(
            node,
            const {
              'host', 'port', 'path', 'origins', 'hosts', 'tokenFile', //
              'stateFile',
              'logVariables',
              'demo',
              'visitorChanges',
              'trustProxy',
            },
            const ['server'],
          );
    return MockServerSettings(
      schema: schema,
      host: _text(all['host']) ?? base.host,
      port: _int(all['port']) ?? base.port,
      path: _text(all['path']) ?? base.path,
      origins: _texts(all['origins']) ?? base.origins,
      hosts: _texts(all['hosts']) ?? base.hosts,
      tokenFile: _text(all['tokenFile']),
      stateFile: _text(all['stateFile']),
      logVariables: _bool(all['logVariables']) ?? base.logVariables,
      demo: _bool(all['demo']) ?? base.demo,
      visitorChanges: _bool(all['visitorChanges']) ?? base.visitorChanges,
      trustProxy: _bool(all['trustProxy']) ?? base.trustProxy,
    );
  }
}
