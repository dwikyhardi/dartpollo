import 'dart:collection';

import 'package:gql/ast.dart';

import 'data/hash.dart';
import 'data/model.dart';
import 'data/mutations.dart';
import 'data/samples.dart';
import 'engine/document.dart';
import 'engine/schema.dart';
import 'engine/source.dart';
import 'link.dart';
import 'settings.dart';
import 'settings_check.dart';

/// A schema with its settings, ready to answer operations.
///
/// Reading a schema takes a moment, so create one for all tests. Then call
/// [link] for each test, which gives every test its own data.
///
/// ```dart
/// final api = MockApi(File('schema.graphql').readAsStringSync());
/// final client = DartpolloClient.fromLink(api.link());
/// ```
class MockApi {
  /// Reads [schema], which is SDL or introspection JSON.
  ///
  /// Throws a `SchemaException` or a [MockSettingsException] when one of them
  /// has a mistake.
  MockApi(String schema, {MockSettings settings = const MockSettings()})
    : this.fromSchema(Schema.parse(schema), settings: settings);

  /// Uses a schema that was read before.
  MockApi.fromSchema(this.schema, {this.settings = const MockSettings()}) {
    final problems = checkSettings(settings, schema);
    if (problems.isNotEmpty) throw MockSettingsException(problems);
    model = Model(schema, settings);
    mutations = Mutations(model);
  }

  // An operation text that is longer than this is checked again every time.
  static const _maxCachedLength = 50000;
  static const _maxCachedTotal = 500000;

  // Parsers are recursive, so deep input is refused before it is parsed.
  static const maxNesting = 200;

  final Schema schema;
  final MockSettings settings;
  late final Model model;
  late final Mutations mutations;

  final LinkedHashMap<String, CheckedDocument> _byText = LinkedHashMap();
  final Expando<CheckedDocument> _byNode = Expando();
  int _cachedTotal = 0;

  /// A link with its own data, failures and list of requests.
  // ignore: use_to_and_as_if_applicable, a new link is not a view of this
  MockLink link() => MockLink(this);

  /// What every mutation changes, or why that is not clear.
  Map<String, MutationPlan> get mutationPlans => mutations.plans;

  /// Custom scalars in results that have no rule. Their fields return an error.
  late final List<String> scalarsWithoutRule = [
    for (final type in schema.types.values)
      if (type.kind == TypeKind.scalar &&
          !builtInScalars.contains(type.name) &&
          !settings.scalars.containsKey(type.name) &&
          _isReturned(type) &&
          customSample(type.name, 'value', _probe) == null)
        type.name,
  ];

  Sample get _probe => Sample(
    seed: 1,
    index: 1,
    typeName: 'Object',
    now: settings.today,
    valueSeed: mix(1, 1),
  );

  bool _isReturned(SchemaType scalar) => schema.types.values.any(
    (type) =>
        !type.name.startsWith('__') &&
        type.fields.values.any((f) => f.type.named == scalar.name),
  );

  /// Parses and checks [text], or returns the earlier result.
  CheckedDocument read(String text) {
    final known = _byText.remove(text);
    if (known != null) return _byText[text] = known;
    if (nestingOf(text) > maxNesting) {
      return CheckedDocument.refused(
        'This operation is nested more than $maxNesting levels deep.',
      );
    }
    final checked = checkSource(schema, text);
    if (text.length > _maxCachedLength) return checked;
    _byText[text] = checked;
    _cachedTotal += text.length;
    while (_cachedTotal > _maxCachedTotal) {
      final oldest = _byText.keys.first;
      _byText.remove(oldest);
      _cachedTotal -= oldest.length;
    }
    return checked;
  }

  /// Checks [document], or returns the earlier result.
  CheckedDocument check(DocumentNode document) =>
      _byNode[document] ??= checkDocument(schema, document);
}
