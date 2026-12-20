import 'dart:convert';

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
  ControlApi(this.server, this.link, this.access);

  static const _pageSize = 25;
  static const _maxFailures = 100;

  final MockServer server;
  final MockLink link;
  final Access access;

  Schema get schema => link.api.schema;
  MockSettings get settings => link.api.settings;

  /// In a demo, visitors may change their own copy of the data.
  bool get canChangeData =>
      access.canChange ||
      settings.server.demo && settings.server.visitorChanges;

  Object run(
    String method,
    String path,
    Map<String, String> query,
    ControlJson body,
  ) {
    try {
      return switch ('$method $path') {
        'GET state' => _state(),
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

  void _needChange() {
    if (!access.canChange) {
      throw const Refusal(403, 'Only the owner of this server can do that.');
    }
  }

  void _needData() {
    if (!canChangeData) {
      throw const Refusal(403, 'The data of this server cannot be changed.');
    }
  }

  // --- Reading ---------------------------------------------------------------

  ControlJson _state() {
    final objects = Objects(link.api.model, link.store);
    final types = [
      for (final type in schema.types.values)
        if (link.api.model.isEntity(type)) type,
    ];
    return {
      'path': settings.server.path,
      'seed': settings.seed,
      'demo': settings.server.demo,
      'canChange': access.canChange,
      'canChangeData': canChangeData,
      'remembers': settings.keepsChanges,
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
    _needData();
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
    _needData();
    final type = _need(body, 'type');
    _type(type);
    return _object(type, link.create(type, _values(body)));
  }

  ControlJson _delete(ControlJson body) {
    _needData();
    final type = _need(body, 'type');
    _type(type);
    link.delete(type, _need(body, 'id'));
    return const {'ok': true};
  }

  ControlJson _restore(ControlJson body) {
    _needData();
    link.store.forget(_need(body, 'type'), _need(body, 'id'));
    return const {'ok': true};
  }

  ControlJson _addFailure(ControlJson body) {
    _needChange();
    if (server.failures.length >= _maxFailures) {
      throw const Refusal(400, 'There are already $_maxFailures failures.');
    }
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
    _needChange();
    final index = body['index'];
    if (index is int && index >= 0 && index < server.failures.length) {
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
        _needData();
        link.resetData();
      case 'requests':
        _needData();
        link.requests.clear();
      case 'failures':
        _needChange();
        link.useFailures(settings.failures);
      default:
        throw const Refusal(
          400,
          '"what" must be "data", "requests" or "failures".',
        );
    }
    return const {'ok': true};
  }
}
