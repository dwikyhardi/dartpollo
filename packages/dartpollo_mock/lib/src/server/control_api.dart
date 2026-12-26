import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../api.dart';
import '../data/mutations.dart';
import '../data/objects.dart';
import '../engine/execute.dart' show FieldFailure;
import '../engine/schema.dart';
import '../link.dart';
import '../settings.dart';
import 'guard.dart';
import 'mock_server.dart';

typedef ControlJson = Map<String, Object?>;

/// Answers the control page.
class ControlApi {
  ControlApi(this.server);

  static const _pageSize = 25;

  final MockServer server;

  /// The data, or a refusal while there is no schema.
  MockLink get link =>
      server.link ??
      (throw const Refusal(
        409,
        'There is no schema yet. Add one on the first screen of the control '
        'page.',
      ));

  Schema get schema => link.api.schema;
  MockSettings get settings => link.api.settings;

  Future<Object> run(
    String method,
    String path,
    Map<String, String> query,
    ControlJson body,
  ) async {
    try {
      return switch ('$method $path') {
        'GET state' => _state(),
        'POST schema' => _saveSchema(
          _need(body, 'fileName'),
          _need(body, 'text'),
        ),
        'POST schema/fetch' => await _fetchSchema(body),
        'GET requests' => _requests(),
        'GET objects' => _objects(query),
        'GET object' => _object(_need(query, 'type'), _need(query, 'id')),
        'POST objects' => _create(body),
        'PUT object' => _update(body),
        'DELETE object' => _delete(body),
        'POST object/restore' => _restore(body),
        'POST failures' => _addFailure(body),
        'PUT failure' => _switchFailure(body),
        'DELETE failure' => _removeFailure(body),
        'POST reset' => _reset(body),
        _ => throw const Refusal(404, 'The control page has no such address.'),
      };
    } on MockSettingsException catch (e) {
      throw Refusal(400, e.problems.map(_withoutPlace).join(' '));
    } on FieldFailure catch (e) {
      throw Refusal(400, e.message);
      // ignore: avoid_catching_errors, the link reports wrong names this way
    } on ArgumentError catch (e) {
      throw Refusal(400, '${e.message}: ${e.invalidValue}');
    }
  }

  static String _withoutPlace(String problem) =>
      problem.replaceFirst(RegExp(r'^(?:request:\d+:\d+|failures\.\d+): '), '');

  static String _need(ControlJson values, String name) {
    final value = values[name];
    if (value is String && value.isNotEmpty) return value;
    throw Refusal(400, '"$name" is missing.');
  }

  // --- Reading ---------------------------------------------------------------

  ControlJson _state() {
    final where = {
      'path': server.settings.path,
      'address': '${server.graphQLAddress}',
      'networkAddresses': [for (final uri in server.networkAddresses) '$uri'],
      'lan': server.settings.lan,
      'schema': server.link == null ? const <String>[] : server.settings.schema,
      'needsSchema': server.link == null,
      'canSave': server.whyCannotSave == null,
      'whyCannotSave': server.whyCannotSave,
      'schemaProblem': server.schemaProblem,
      'folder': server.folder ?? Directory.current.path,
    };
    if (server.link == null) return where;
    final objects = Objects(link.api.model, link.store);
    final types = [
      for (final type in schema.types.values)
        if (link.api.model.isEntity(type)) type,
    ];
    return {
      ...where,
      'seed': settings.seed,
      'remembers': settings.remember,
      'changes': link.store.changed.length,
      'failures': _failures(),
      'types': [
        for (final type in types)
          {
            'name': type.name,
            'count': objects.countAll(type),
            'changed': link.store.changed
                .where((ref) => ref.type == type.name)
                .length,
          },
      ],
      'mutations': [
        for (final MutationPlan plan in link.api.mutationPlans.values)
          {
            'name': plan.field.name,
            'recognised': plan.isRecognised,
            'description': plan.description,
          },
      ],
      'scalarsWithoutRule': link.api.scalarsWithoutRule,
    };
  }

  List<ControlJson> _failures() => [
    for (final (index, failure) in server.failures.indexed)
      {
        'index': index,
        'name': failure.name,
        'target': failure.target,
        'effect': failure.effect,
        'chance': failure.chance,
        'enabled': failure.enabled,
      },
  ];

  ControlJson _requests() => {
    'requests': [
      for (final request in link.requests.reversed)
        {
          'time': request.time.toUtc().toIso8601String(),
          'operation': request.operationName,
          'type': request.type,
          'fields': request.fields,
          'status': request.status,
          'errorCount': request.errorCount,
          'errors': request.errors,
          'failures': request.failures,
          'milliseconds': request.duration.inMilliseconds,
          'variables': request.variables,
        },
    ],
  };

  SchemaType _type(String name) {
    final type = schema.types[name];
    if (type == null || !link.api.model.isEntity(type)) {
      throw Refusal(404, 'There is no type "$name" with an ID.');
    }
    return type;
  }

  ControlJson _objects(Map<String, String> query) {
    final type = _type(_need(query, 'type'));
    final offset = int.tryParse(query['offset'] ?? '') ?? 0;
    final all = Objects(link.api.model, link.store).all(type);
    final search = query['search']?.trim().toLowerCase() ?? '';
    final changed = {
      for (final ref in link.store.changed)
        if (ref.type == type.name) ref.id,
    };
    final found = [
      for (final object in all)
        if (search.isEmpty || _summary(object, search) != null) object,
    ];
    return {
      'total': found.length,
      'deleted': link.store.deletedOf(type.name),
      'objects': [
        for (final object
            in found.skip(offset < 0 ? 0 : offset).take(_pageSize))
          {
            'id': object.id,
            'label': _summary(object, ''),
            'isNew': link.store.isCreated(type.name, object.id),
            'isChanged': changed.contains(object.id),
          },
      ],
    };
  }

  /// The first texts of an object, or null when [search] is not in there.
  String? _summary(MockObject object, String search) {
    final objects = Objects(link.api.model, link.store);
    final texts = <String>[];
    for (final field in object.type.fields.values) {
      if (field.type.named != 'String' ||
          field.type.isList ||
          field.args.isNotEmpty) {
        continue;
      }
      final value = objects.read(object, field);
      if (value is String && value.isNotEmpty) texts.add(value);
      if (texts.length == 3) break;
    }
    final text = texts.join(', ');
    final isFound =
        search.isEmpty ||
        object.id.toLowerCase().contains(search) ||
        text.toLowerCase().contains(search);
    if (!isFound) return null;
    return text.length > 120 ? '${text.substring(0, 120)}...' : text;
  }

  ControlJson _object(String typeName, String id) {
    final type = _type(typeName);
    final values = link.read(typeName, id);
    if (values == null) throw Refusal(404, '$typeName "$id" was deleted.');
    final key = link.api.model.keyOf(type)!.name;
    return {
      'type': typeName,
      'id': id,
      'key': key,
      'values': {...values}..remove(key),
      'fields': {
        for (final name in values.keys) name: '${type.fields[name]!.type}',
      },
      'changed': [...link.store.valuesOf(typeName, id).keys],
      'isNew': link.store.isCreated(typeName, id),
    };
  }

  // --- Changing --------------------------------------------------------------

  static ControlJson _values(ControlJson body) {
    final values = body['values'];
    if (values is ControlJson) return values;
    throw const Refusal(400, '"values" must be an object.');
  }

  /// Only the values that differ are stored, so the rest stays generated.
  ControlJson _update(ControlJson body) {
    final type = _need(body, 'type');
    final id = _need(body, 'id');
    _type(type);
    final current = link.read(type, id);
    if (current == null) throw Refusal(404, '$type "$id" was deleted.');
    final changed = {
      for (final MapEntry(:key, :value) in _values(body).entries)
        if (!current.containsKey(key) ||
            jsonEncode(current[key]) != jsonEncode(value))
          key: value,
    };
    if (changed.isNotEmpty) link.update(type, id, changed);
    return _object(type, id);
  }

  ControlJson _create(ControlJson body) {
    final type = _need(body, 'type');
    _type(type);
    return _object(type, link.create(type, _values(body)));
  }

  ControlJson _delete(ControlJson body) {
    final type = _need(body, 'type');
    _type(type);
    link.delete(type, _need(body, 'id'));
    return const {'ok': true};
  }

  ControlJson _restore(ControlJson body) {
    link.store.forget(_need(body, 'type'), _need(body, 'id'));
    return const {'ok': true};
  }

  ControlJson _addFailure(ControlJson body) {
    // JSON is also YAML, so both accept and refuse the same.
    final failure = MockSettings.fromYaml(
      jsonEncode({
        'failures': [body],
      }),
      name: 'request',
    ).failures.single;
    link.fail(failure);
    return {'failures': _failures()};
  }

  int _index(ControlJson body) {
    final index = body['index'];
    if (index is int && index >= 0 && index < server.failures.length) {
      // The failure as the page shows it. A reload or another page can have
      // changed the list since then.
      final shown = body['failure'];
      if (shown is ControlJson &&
          _failures()[index].entries.any(
            (entry) =>
                entry.key != 'enabled' && shown[entry.key] != entry.value,
          )) {
        throw const Refusal(
          409,
          'The list of failures has changed, so nothing was done. Look at the '
          'new list and try again.',
        );
      }
      return index;
    }
    throw const Refusal(404, 'There is no such failure. Reload the page.');
  }

  ControlJson _switchFailure(ControlJson body) {
    final index = _index(body);
    server.failures[index] = server.failures[index].copyWith(
      enabled: body['enabled'] == true,
    );
    return {'failures': _failures()};
  }

  ControlJson _removeFailure(ControlJson body) {
    server.failures.removeAt(_index(body));
    return {'failures': _failures()};
  }

  ControlJson _reset(ControlJson body) {
    switch (body['what']) {
      case 'data':
        link.resetData();
      case 'requests':
        link.requests.clear();
      case 'failures':
        link.useFailures(settings.failures);
      default:
        throw const Refusal(
          400,
          '"what" must be "data", "requests" or "failures".',
        );
    }
    return const {'ok': true};
  }

  // --- Schema ----------------------------------------------------------------

  void _needCanSave() {
    if (server.whyCannotSave case final reason?) throw Refusal(409, reason);
  }

  /// Checks a schema and saves it, so that the server can start with it.
  ControlJson _saveSchema(String fileName, String text) {
    _needCanSave();
    final isJson = text.trimLeft().startsWith('{');
    try {
      MockApi.fromSchema(Schema.parse(text, name: fileName));
    } on SchemaException catch (e) {
      throw Refusal(
        400,
        '${e.message}\nFix the file and add it again, or pick another one.',
      );
    }
    try {
      final save = server.saveSchema!;
      return {'saved': save(isJson ? 'schema.json' : 'schema.graphql', text)};
    } on MockServerException catch (e) {
      throw Refusal(409, e.message);
    } on FileSystemException catch (e) {
      throw Refusal(
        500,
        'Cannot save the schema in ${server.folder}: '
        '${e.osError?.message ?? e.message}. Move the mock server to a folder '
        'you can change, such as your Documents folder, and try again.',
      );
    }
  }

  static const _waitForSchema = Duration(seconds: 30);

  /// Asks a GraphQL server for its schema and saves it.
  Future<ControlJson> _fetchSchema(ControlJson body) async {
    // Before the download, which can send a key to the other server.
    _needCanSave();
    final address = _need(body, 'address').trim();
    final uri = Uri.tryParse(address);
    if (uri == null ||
        !const {'http', 'https'}.contains(uri.scheme) ||
        uri.host.isEmpty) {
      throw Refusal(
        400,
        '"$address" is not a web address. Paste the address of the GraphQL '
        'server, such as https://api.example.com/graphql.',
      );
    }
    final authorization = switch (body['authorization']) {
      final String text => text.trim(),
      _ => '',
    };
    if (!RegExp(r'^[\t\x20-\x7f]*$').hasMatch(authorization)) {
      throw const Refusal(
        400,
        'The "authorization" field has a character that cannot be sent, such '
        'as "…" or a curly quote. Copy the whole key again and paste it.',
      );
    }
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    final int status;
    final Object? json;
    try {
      final request = await client.postUrl(uri);
      request.headers
        ..contentType = ContentType.json
        ..set('accept', 'application/json');
      if (authorization.isNotEmpty) {
        request.headers.set('authorization', authorization);
      }
      request.write(jsonEncode({'query': introspectionQuery}));
      final response = await request.close().timeout(_waitForSchema);
      status = response.statusCode;
      final text = await utf8.decodeStream(response).timeout(_waitForSchema);
      json = status == 200 ? jsonDecode(text) : null;
    } on FormatException {
      throw Refusal(
        502,
        'The server at $address did not answer with GraphQL. Check that the '
        'address ends with the GraphQL path, such as /graphql, or ask the team '
        'for the schema file.',
      );
    } on TimeoutException {
      throw Refusal(
        502,
        'The server at $address did not answer in ${_waitForSchema.inSeconds} '
        'seconds. Check the address, or ask the team for the schema file.',
      );
    } on IOException catch (e) {
      throw Refusal(
        502,
        'Cannot reach $address: ${e is SocketException ? e.message : e}. Check '
        'the address, or ask the team for the schema file.',
      );
    } finally {
      client.close(force: true);
    }
    if (status == 401 || status == 403) {
      throw Refusal(
        502,
        'The server at $address answered $status: it needs a login. Paste a '
        'key into the "authorization" field, such as "Bearer abc123", and try '
        'again.',
      );
    }
    if (status != 200) {
      throw Refusal(
        502,
        'The server at $address answered HTTP $status. Check the address, or '
        'ask the team for the schema file.',
      );
    }
    final data = json is Map ? json['data'] : null;
    if (data is! Map || data['__schema'] == null) {
      final errors = json is Map ? json['errors'] : null;
      final first = errors is List && errors.isNotEmpty ? errors.first : null;
      final reason = first is Map ? ': ${first['message']}' : '';
      throw Refusal(
        502,
        'The server at $address did not share its schema$reason. Some servers '
        'switch this off. Ask its team for the schema file, and add that '
        'instead.',
      );
    }
    return _saveSchema(
      'schema.json',
      const JsonEncoder.withIndent('  ').convert({'data': data}),
    );
  }
}

/// Asks a server for its whole schema. It leaves out newer fields, such as
/// `isOneOf`, so that older servers answer too.
const introspectionQuery = '''
query IntrospectionQuery {
  __schema {
    queryType { name }
    mutationType { name }
    subscriptionType { name }
    types { ...FullType }
    directives {
      name
      description
      locations
      args { ...InputValue }
    }
  }
}

fragment FullType on __Type {
  kind
  name
  description
  fields(includeDeprecated: true) {
    name
    description
    args { ...InputValue }
    type { ...TypeRef }
    isDeprecated
    deprecationReason
  }
  inputFields { ...InputValue }
  interfaces { ...TypeRef }
  enumValues(includeDeprecated: true) {
    name
    description
    isDeprecated
    deprecationReason
  }
  possibleTypes { ...TypeRef }
}

fragment InputValue on __InputValue {
  name
  description
  type { ...TypeRef }
  defaultValue
}

fragment TypeRef on __Type {
  kind
  name
  ofType {
    kind
    name
    ofType {
      kind
      name
      ofType {
        kind
        name
        ofType {
          kind
          name
          ofType {
            kind
            name
            ofType {
              kind
              name
              ofType { kind name }
            }
          }
        }
      }
    }
  }
}
''';
