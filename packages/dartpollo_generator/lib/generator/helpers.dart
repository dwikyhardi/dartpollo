import 'package:build/build.dart';
import 'package:collection/collection.dart' show IterableExtension;
import 'package:dartpollo_generator/generator/ephemeral_data.dart';
import 'package:gql/ast.dart';

typedef IterableFunction<T, U> = U Function(T i);
typedef MergeAbleFunction<T> = T Function(T oldT, T newT);

/// a list of dart lang keywords
List<String> dartKeywords = const [
  'abstract',
  'else',
  'import',
  'super',
  'as',
  'enum',
  'in',
  'switch',
  'assert',
  'export',
  'interface',
  'sync',
  'async',
  'extends',
  'is',
  'this',
  'await',
  'extension',
  'library',
  'throw',
  'break',
  'external',
  'mixin',
  'true',
  'case',
  'factory',
  'new',
  'try',
  'catch',
  'false',
  'null',
  'typedef',
  'class',
  'final',
  'on',
  'var',
  'const',
  'finally',
  'operator',
  'void',
  'continue',
  'for',
  'part',
  'while',
  'covariant',
  'Function',
  'rethrow',
  'with',
  'default',
  'get',
  'return',
  'yield',
  'deferred',
  'hide',
  'set',
  'do',
  'if',
  'show',
  'dynamic',
  'implements',
  'static',
];

/// normalizes name
/// _variable => $variable
/// __typename => $$typename
/// new -> kw$new
String normalizeName(String name) {
  final regExp = RegExp(r'^(_+)([\w$]*)$');
  final matches = regExp.allMatches(name);

  if (matches.isNotEmpty) {
    final match = matches.elementAt(0);
    final fieldName = match.group(2)!;

    return fieldName.padLeft(name.length, r'$');
  }

  if (dartKeywords.contains(name.toLowerCase())) {
    return 'kw\$$name';
  }

  return name;
}

/// [name] for a type. `Function` is the only name in Pascal case that Dart does
/// not allow, and `Equatable` is the mixin of the generated classes. Both are
/// fine as a part of a longer name.
String escapeTypeName(String name) => name.replaceFirstMapped(
  RegExp(r'^(Function|Equatable)(?=\??$)'),
  (match) => 'Kw\$${match[1]}',
);

const _objectMembers = {
  'hashCode',
  'noSuchMethod',
  'runtimeType',
  'toString',
};

const Set<String> _classMembers = {
  ..._objectMembers,
  'props',
  'stringify',
  'toJson',
  // The class uses these names itself, so a field would hide them.
  'List',
  'Map',
  'Object',
  'String',
  'override',
};

/// [name] for a field of a generated class, which cannot have the name of
/// another member.
/// props => kw$props
String escapeClassMember(String name) =>
    _classMembers.contains(name) ? 'kw\$$name' : name;

/// [name] for a value of a generated enum, which cannot have the name of
/// another member.
/// index => kw$index
String escapeEnumMember(String name) =>
    const {..._objectMembers, 'index', 'values'}.contains(name)
    ? 'kw\$$name'
    : name;

/// Merge multiple values from an iterable given a predicate without modifying
/// the original iterable.
extension ExtensionsOnIterable<T, U> on Iterable<T> {
  /// Merge multiple values from an iterable given a predicate without modifying
  /// the original iterable.
  Iterable<T> mergeDuplicatesBy(
    IterableFunction<T, U> fn,
    MergeAbleFunction<T> mergeFn,
  ) {
    final values = <U, T>{};
    for (final i in this) {
      values.update(fn(i), (oldI) => mergeFn(oldI, i), ifAbsent: () => i);
    }
    return values.values.toList();
  }

  /// Remove duplicated values from an iterable given a predicate without
  /// modifying the original iterable.
  Iterable<T> removeDuplicatedBy(IterableFunction<T, U> fn) {
    final seen = <U>{};
    return where((i) => seen.add(fn(i))).toList();
  }
}

/// Check if [obj] has value (isn't null or empty).
bool hasValue(Object? obj) {
  if (obj is Iterable) {
    return obj.isNotEmpty;
  }
  return obj != null && obj.toString().isNotEmpty;
}

/// [text] as a Dart string literal.
///
/// Text from a schema or an operation can contain anything. It must not be able
/// to end the literal and continue as code.
String dartStringLiteral(String text) =>
    "'${escapeBeyondQuotes(text).replaceAll("'", r"\'").replaceAll('\n', r'\n')}'";

/// [text] with the escapes it needs inside a GraphQL string.
///
/// gql's `printNode` writes the value of a text node as it is, so a document
/// that is sent must already hold these escapes.
String graphqlStringContent(String text) => text.replaceAllMapped(
  RegExp(r'["\\\x00-\x1f]'),
  (match) => switch (match[0]!) {
    '"' => r'\"',
    r'\' => r'\\',
    '\n' => r'\n',
    '\r' => r'\r',
    '\t' => r'\t',
    final other =>
      '\\u${other.codeUnitAt(0).toRadixString(16).padLeft(4, '0')}',
  },
);

/// Escapes what `literalString` of `code_builder` leaves as it is. That function
/// only handles quotes and line feeds.
String escapeBeyondQuotes(String text) => text
    .replaceAll(r'\', r'\\')
    .replaceAll(r'$', r'\$')
    .replaceAll('\r', r'\r');

/// Proceeds deprecated annotation
List<String> proceedDeprecated(
  List<DirectiveNode>? directives,
) {
  final annotations = <String>[];

  final deprecatedDirective = directives?.firstWhereOrNull(
    (directive) => directive.name.value == 'deprecated',
  );

  if (deprecatedDirective != null) {
    final reasonValueNode = deprecatedDirective.arguments
        .firstWhereOrNull((argument) => argument.name.value == 'reason')
        ?.value;

    final reason = reasonValueNode is StringValueNode
        ? reasonValueNode.value
        : 'No longer supported';

    annotations.add('Deprecated(${dartStringLiteral(reason)})');
  }

  return annotations;
}

/// Logger function
void logFn(Context context, int align, Object logObject) {
  if (!context.log) return;
  log.fine('${List.filled(align, '|   ').join()}$logObject');
}
