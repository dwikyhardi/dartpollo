@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:dartpollo_mock/src/engine/document.dart';
import 'package:dartpollo_mock/src/engine/execute.dart';
import 'package:dartpollo_mock/src/engine/schema.dart';
import 'package:gql/ast.dart';
import 'package:test/test.dart';

typedef Json = Map<String, Object?>;

/// Operations whose result differs from `graphql-js` in a way we accept, with
/// the reason. See "Differences from graphql-js" in the package README.
const knownDifferences = {
  '{ animals { name } }':
      'The message for a value without "__typename" says how to fix it.',
  'query A { int } schema { query: A }':
      'Types inside a misplaced schema definition are not checked.',
};

/// Compares the Dart engine with results written by `graphql-js`. Run
/// `npm run golden` in `tool/parity` to write them again.
void main() {
  final path = Platform.environment['PARITY_FILE'] ?? 'test/parity/golden.json';
  final golden = jsonDecode(File(path).readAsStringSync()) as Json;
  final schemas = {
    for (final MapEntry(:key, :value) in (golden['schemas']! as Json).entries)
      key: Schema.parse(value! as String),
  };
  final root = golden['root']! as Json;

  final cases = (golden['cases']! as List).cast<Json>();
  for (final (index, item) in cases.indexed) {
    final query = item['query']! as String;
    final variables = (item['variables'] ?? const <String, Object?>{}) as Json;
    test('${item['group']} #$index: $query $variables', () {
      final schema = schemas[item['schema']]!;
      final document = checkSource(schema, query);
      final ExecutionResult result;
      if (document.operations.length == 1 &&
          document.operations.single.type == OperationType.subscription &&
          document.errors.isEmpty) {
        markTestSkipped('Subscriptions are refused before they run.');
        return;
      } else {
        result = execute(
          schema: schema,
          document: document,
          operationName: item['operationName'] as String?,
          variables: variables,
          root: item['root'] ?? root,
          resolve: _resolve,
          resolveType: (_, value) =>
              value is Map ? value['__typename'] as String? : null,
        );
      }
      final actual = jsonDecode(jsonEncode(result.toJson())) as Json;
      final expected = item['expected']! as Json;
      if (expected.remove('syntax') == true) {
        // Both refuse the text. The wording comes from different parsers.
        expect(actual.keys, ['errors']);
        expect(_messages(actual).first, startsWith('Syntax Error'));
        return;
      }
      expect(actual['data'], expected['data']);
      expect(actual.containsKey('data'), expected.containsKey('data'));
      final messages = _messages(actual)..sort();
      final expectedMessages = _messages(expected)..sort();
      if (knownDifferences.containsKey(query) &&
          !const ListEquality<String>().equals(messages, expectedMessages)) {
        return;
      }
      expect(messages, expectedMessages);
      expect(_paths(actual), _paths(expected));
      // Validation errors point to the argument name instead of the value, and
      // so does an explicit null for a variable.
      if (expected.containsKey('data') && !variables.containsValue(null)) {
        expect(_locations(actual), _locations(expected));
      }
    });
  }

  for (final MapEntry(:key, :value)
      in (golden['introspection']! as Json).entries) {
    test('introspection of $key', () {
      expect(introspect(schemas[key]!), _sorted(value));
    });
    test('introspection JSON of $key builds the same schema', () {
      final schema = Schema.parse(jsonEncode({'data': value}));
      expect(introspect(schema), _sorted(value));
    });
  }
}

Object? introspect(Schema schema) {
  final query = File('test/parity/introspection.graphql').readAsStringSync();
  final result = execute(
    schema: schema,
    document: checkSource(schema, query),
    resolve: _resolve,
    resolveType: (_, _) => null,
  );
  expect(result.errors, isEmpty);
  return _sorted(jsonDecode(jsonEncode(result.data)));
}

/// Orders the lists whose order has no meaning.
Object? _sorted(Object? json) {
  final schema = (json! as Json)['__schema']! as Json;
  for (final key in ['types', 'directives']) {
    (schema[key]! as List).cast<Json>().sortBy((t) => t['name']! as String);
  }
  for (final type in (schema['types']! as List).cast<Json>()) {
    (type['possibleTypes'] as List?)?.cast<Json>().sortBy(
      (t) => t['name']! as String,
    );
  }
  // gql cannot parse this location, which is newer than the parser.
  for (final directive in (schema['directives']! as List).cast<Json>()) {
    (directive['locations']! as List).remove('DIRECTIVE_DEFINITION');
  }
  return json;
}

final bool _fuzzed = Platform.environment.containsKey('PARITY_FILE');
final RegExp _conflict = RegExp('^(Fields ".*?" conflict) because.*');

/// Random operations have conflicts that span several fragments. Both engines
/// find the same conflicting names, but describe and count the pairs
/// differently, so only the names are compared for them. With two fragments of
/// one name, `graphql-js` can also miss that the second one contains itself.
List<String> _messages(Json result) {
  final messages = [
    for (final error in (result['errors'] ?? const <Object?>[]) as List)
      (error as Json)['message']! as String,
  ];
  if (!_fuzzed) return messages;
  if (messages.any((m) => m.startsWith('There can be only one fragment'))) {
    messages.removeWhere((m) => m.startsWith('Cannot spread fragment'));
  }
  return [
    ...messages.where((m) => !_conflict.hasMatch(m)),
    ...{
      for (final m in messages)
        if (_conflict.firstMatch(m) case final match?) match[1]!,
    },
  ];
}

List<Object?> _paths(Json result) => [
  for (final error in (result['errors'] ?? const <Object?>[]) as List)
    if (!_fuzzed || (error as Json)['path'] != null) (error as Json)['path'],
];

List<Object?> _locations(Json result) => [
  for (final error in (result['errors'] ?? const <Object?>[]) as List)
    (error as Json)['locations'],
];

Object? _resolve(FieldCall call) {
  final source = call.source;
  final value = source is Map ? source[call.field.name] : null;
  if (value is Map && value.containsKey(r'$error')) {
    throw FieldFailure(value[r'$error']! as String);
  }
  if (value is Map && value.containsKey(r'$args')) return call.args;
  return value;
}
