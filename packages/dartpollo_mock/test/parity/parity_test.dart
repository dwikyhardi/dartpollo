@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:dartpollo_mock/src/engine/document.dart';
import 'package:dartpollo_mock/src/engine/execute.dart';
import 'package:dartpollo_mock/src/engine/schema.dart';
import 'package:test/test.dart';

typedef Json = Map<String, Object?>;

/// Messages that differ from `graphql-js` in a way we accept, by query and its
/// message. The value is our message, or null when we do not report the error.
/// See "Differences from graphql-js" in the package README.
const Map<(String, String), String?> knownMessages = {
  // Says how to fix a value without "__typename".
  (
    '{ animals { name } }',
    'Abstract type "Animal" must resolve to an Object type at runtime for '
        'field "Root.animals". Either the "Animal" type should provide a '
        '"resolveType" function or each possible type should provide an '
        '"isTypeOf" function.',
  ): 'Abstract type "Animal" must resolve to an Object type at runtime for '
      'field "Root.animals". Add a "__typename" to the value '
      '{ name: "No type" }.',
  // Types inside a misplaced schema definition are not checked.
  ('query A { int } schema { query: A }', 'Unknown type "A".'): null,
};

/// Errors whose location differs from `graphql-js` in a way we accept. Only
/// names have a position in the documents that `gql` parses.
final List<RegExp> knownLocations = [
  // Point to the name of the argument or variable instead of the value.
  RegExp('^(Int|Float|String|Boolean|ID|Enum ".*?") cannot represent '),
  RegExp('^Value ".*?" does not exist in '),
  RegExp('^Expected value of (non-null )?type '),
  RegExp('^Within OneOf Input Object type '),
  // Points to the field instead of the variable, or nowhere for a directive.
  RegExp('^Argument ".*?" has invalid value: Expected variable '),
  // Points to the field instead of its selection.
  RegExp('^Field ".*?" must not have a selection '),
  // Points to the variable, but not to the operation as well.
  RegExp('^Variable ".*?" is not defined'),
  // Points to the name in the type instead of the "[" before it.
  RegExp('^Variable ".*?" cannot be non-input type '),
  // Points to the name instead of the start of the definition.
  RegExp('^The ".*?" definition is not executable'),
  // There is no name to point to.
  RegExp('^This anonymous operation must be the only '),
  RegExp('^The schema definition is not executable'),
  RegExp('^The (query|mutation|subscription) operation is not supported '),
  RegExp(r'^Syntax Error: Unexpected <EOF>\.$'),
];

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
      final result = execute(
        schema: schema,
        document: document,
        operationName: item['operationName'] as String?,
        variables: variables,
        root: item['root'] ?? root,
        resolve: _resolve,
        resolveType: (_, value) =>
            value is Map ? value['__typename'] as String? : null,
      );
      final actual = jsonDecode(jsonEncode(result.toJson())) as Json;
      final expected = item['expected']! as Json;
      if (expected.remove('syntax') == true) {
        // Both refuse the text. The wording comes from different parsers.
        expect(actual.keys, ['errors']);
        final error = _errors(actual).single;
        expect(error['message'], startsWith('Syntax Error'));
        final other = _errors(expected).single;
        _expectLocations(
          query,
          [error],
          [
            {...other, 'message': error['message']},
          ],
        );
        return;
      }
      expect(actual['data'], expected['data']);
      expect(actual.containsKey('data'), expected.containsKey('data'));
      final expectedErrors = [
        for (final error in _errors(expected))
          if (knownMessages.containsKey((query, error['message'])))
            if (knownMessages[(query, error['message'])] case final ours?)
              {...error, 'message': ours}
            else
              ...const <Json>[]
          else
            error,
      ];
      expect(
        _messages(_errors(actual))..sort(),
        _messages(expectedErrors)..sort(),
      );
      expect(_paths(_errors(actual)), _paths(expectedErrors));
      // Random operations have conflicts with other pairs of fields.
      if (!_fuzzed) _expectLocations(query, _errors(actual), expectedErrors);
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
List<String> _messages(List<Json> errors) {
  final messages = [for (final error in errors) error['message']! as String];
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

List<Json> _errors(Json result) => [...?(result['errors'] as List?)?.cast()];

List<Object?> _paths(List<Json> errors) => [
  for (final error in errors)
    if (!_fuzzed || error['path'] != null) error['path'],
];

/// Compares where the errors point to. The locations in [knownLocations] must
/// still be the start of a name in [query], if there are any.
void _expectLocations(String query, List<Json> actual, List<Json> expected) {
  bool isKnown(Json error) =>
      knownLocations.any((r) => r.hasMatch(error['message']! as String));
  List<String> shown(List<Json> errors) => [
    for (final error in errors)
      if (!isKnown(error)) '${error['message']} ${error['locations']}',
  ]..sort();

  expect(shown(actual), shown(expected));
  final lines = query.split('\n');
  for (final error in actual.where(isKnown)) {
    final locations = (error['locations'] ?? const <Object?>[]) as List;
    for (final location in locations.cast<Json>()) {
      final line = lines[(location['line']! as int) - 1];
      final start = (location['column']! as int) - 1;
      expect(line.substring(start), matches(r'^[$@]?\w'), reason: '$error');
      expect(line.substring(0, start), isNot(matches(r'\w$')));
    }
  }
}

Object? _resolve(FieldCall call) {
  final source = call.source;
  final value = source is Map ? source[call.field.name] : null;
  if (value is Map && value.containsKey(r'$error')) {
    throw FieldFailure(value[r'$error']! as String);
  }
  if (value is Map && value.containsKey(r'$args')) return call.args;
  return value;
}
