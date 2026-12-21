import 'package:dartpollo_generator/generator/errors.dart';
import 'package:dartpollo_generator/optimization/batched_ast_processor.dart';
import 'package:dartpollo_generator/services/generation_service.dart';
import 'package:gql/ast.dart';
import 'package:gql/language.dart';
import 'package:source_span/source_span.dart';

/// What went wrong, in words for the page, with a place to look when known.
class Problem {
  Problem(this.message, {this.path, this.span, this.scalar});

  final String message;
  final String? path;
  final SourceSpan? span;

  /// The scalar that needs a `scalar_mapping` entry, when that is the problem.
  final String? scalar;

  // Messages repeat names from the input, and drawing a name of many thousand
  // characters freezes the page.
  static const int _maxLength = 500;

  Map<String, Object?> toJson() => {
    'message': message.length > _maxLength
        ? '${message.substring(0, _maxLength)}…'
        : message,
    'path': path ?? span?.sourceUrl?.toString(),
    'line': span == null ? null : span!.start.line + 1,
    'column': span == null ? null : span!.start.column + 1,
    'scalar': (scalar?.length ?? 0) > _maxLength ? null : scalar,
  };
}

/// Turns anything the builder throws into a [Problem].
Problem describeProblem(Object error, Map<String, String> files) {
  switch (error) {
    case StackOverflowError():
      return _tooDeep(files);
    case SourceSpanException(:final message, :final span):
      return _syntaxProblem(message, span, files);
    case MissingScalarConfigurationException(:final scalarName):
      return Problem(
        'The schema uses the custom scalar "$scalarName", which has no Dart '
        'type yet. Add it under Options, Scalars.',
        span: _Sources(files).typeName(scalarName),
        scalar: scalarName,
      );
    case MissingRootTypeException(:final rootTypeName):
      return Problem(
        'The schema has no "$rootTypeName" root type, which this operation '
        'needs.',
        span: _Sources(files).operation(rootTypeName),
      );
    case MissingFragmentException(:final fragmentName, :final className):
      final spread = _Sources(files).missingSpread();
      return Problem(
        'The fragment "${spread?.name.value ?? fragmentName}" used in '
        '$className is not defined in the operations or fragments.',
        span: spread?.name.span,
      );
    case DuplicatedClassesException(:final a):
      return Problem(
        'Two different selections would both generate a class named '
        '"${a.name.namePrintable}". Give one of the fields an alias, or use a '
        'pathed naming scheme.',
      );
    case MissingFilesException(:final globPattern):
      return Problem(
        'Nothing to generate from in $globPattern.',
        path: files.containsKey(globPattern) ? globPattern : null,
      );
    case MissingBuildConfigurationException():
      return Problem(error.toString());
    case BatchValidationError():
      return Problem('The operations need at least one query or mutation.');
    case GenerationProcessError(:final message):
      return _generatorProblem(message, files);
    default:
      return _generatorProblem(error.toString(), files);
  }
}

Problem _tooDeep(Map<String, String> files) => Problem(
  'The generator ran out of space. Usual causes: fragments that spread each '
  'other in a circle, or selections nested very deeply.',
  span: _Sources(files).fragmentCycle(),
);

const Map<String, String> _tokens = {
  'eof': 'the end of the file',
  'bang': '"!"',
  'dollar': r'"$"',
  'amp': '"&"',
  'parenL': '"("',
  'parenR': '")"',
  'spread': '"..."',
  'colon': '":"',
  'equals': '"="',
  'at': '"@"',
  'bracketL': '"["',
  'bracketR': '"]"',
  'braceL': '"{"',
  'braceR': '"}"',
  'pipe': '"|"',
  'name': 'a name',
  'int': 'a number',
  'float': 'a number',
  'string': 'a string',
  'blockString': 'a string',
};

Problem _syntaxProblem(
  String message,
  SourceSpan? span,
  Map<String, String> files,
) {
  final readable = message == 'Syntax Error'
      ? 'Unexpected character'
      : message.replaceAllMapped(
          RegExp(r'TokenKind\.(\w+)'),
          (m) => _tokens[m[1]] ?? m[1]!,
        );
  if (span != null) {
    final text = files[span.sourceUrl?.toString()] ?? '';
    final atEnd = span.start.offset >= text.trimRight().length;
    return Problem(
      atEnd ? '$readable, but the text ends here.' : readable,
      span: span,
    );
  }

  // The parser gives no position when the text ends too early.
  for (final MapEntry(key: path, value: text) in files.entries) {
    try {
      parseString(text, url: path);
    } on SourceSpanException {
      final file = SourceFile.fromString(text, url: path);
      return Problem(
        '$readable, but the text ends here.',
        span: file.span(text.trimRight().length, text.length),
      );
    } on Object {
      continue;
    }
  }
  return Problem(readable);
}

final RegExp _printedName = RegExp(r"[\w$:]+\(name:r'([^']*)'\)");
final RegExp _wrapper = RegExp(
  r'^(Failed to generate (library|definitions): |Exception: |GenerationProcessError: )+',
);
final RegExp _missingField = RegExp(
  r'^Field (\S+) was not found in GraphQL type (\w+)',
);
final RegExp _missingType = RegExp(r'^Type (\w+) was not found in schema');

Problem _generatorProblem(String raw, Map<String, String> files) {
  final message = raw
      .replaceAllMapped(_printedName, (m) => m[1]!)
      .replaceFirst(_wrapper, '')
      .split('\nContext:')
      .first
      .trim();
  // The generator wraps a stack overflow in its own error.
  if (message == 'Stack Overflow') return _tooDeep(files);
  final sources = _Sources(files);

  if (_missingField.firstMatch(message) case final match?) {
    final [field, type] = [match[1]!, match[2]!];
    return Problem(
      'The type "$type" has no field "$field".',
      span: sources.field(field, type),
    );
  }
  if (_missingType.firstMatch(message) case final match?) {
    return Problem(
      'The type "${match[1]}" is not in the schema.',
      span: sources.typeName(match[1]!),
    );
  }
  // Internal failures name Dart classes, and compiled JavaScript renames them.
  if (message.contains(
    RegExp('minified:|is not a subtype|Null check|Bad state|NoSuchMethod'),
  )) {
    return Problem(
      'The generator cannot handle this input and gave no usable reason. '
      'Check that every selected object has fields and that the operations '
      'match the schema.',
    );
  }
  return Problem(message);
}

/// Finds the source text behind errors that carry only a name.
class _Sources {
  _Sources(Map<String, String> files) {
    for (final MapEntry(key: path, value: text) in files.entries) {
      try {
        parseString(text, url: path).accept(_index);
      } on Object {
        continue;
      }
    }
  }

  final _Index _index = _Index();

  SourceSpan? typeName(String name) => _index.typeNames[name]?.span;

  FragmentSpreadNode? missingSpread() => _index.spreads
      .where((s) => !_index.fragments.containsKey(s.name.value))
      .firstOrNull;

  SourceSpan? operation(String rootType) {
    final operation = _index.operations
        .where((o) => _rootType(o.type) == rootType)
        .firstOrNull;
    final first = operation?.selectionSet.selections.firstOrNull;
    return operation?.name?.span ??
        (first is FieldNode ? first.name.span : null);
  }

  SourceSpan? fragmentCycle() {
    bool reaches(String from, String target, Set<String> seen) {
      for (final spread in _index.spreadsIn(_index.fragments[from])) {
        if (spread == target) return true;
        if (seen.add(spread) && reaches(spread, target, seen)) return true;
      }
      return false;
    }

    return _index.fragments.entries
        .where((e) => reaches(e.key, e.key, {}))
        .firstOrNull
        ?.value
        .name
        .span;
  }

  /// The selection of [field] on [type], found by following the selected types.
  SourceSpan? field(String field, String type) {
    SourceSpan? search(SelectionSetNode? set, String? parent) {
      for (final selection in set?.selections ?? const <SelectionNode>[]) {
        final SourceSpan? found;
        if (selection is FieldNode) {
          if (parent == type && selection.name.value == field) {
            return selection.name.span;
          }
          found = search(
            selection.selectionSet,
            _index.fieldTypes['$parent.${selection.name.value}'],
          );
        } else if (selection is InlineFragmentNode) {
          found = search(
            selection.selectionSet,
            selection.typeCondition?.on.name.value ?? parent,
          );
        } else {
          found = null;
        }
        if (found != null) return found;
      }
      return null;
    }

    for (final operation in _index.operations) {
      final found = search(operation.selectionSet, _rootType(operation.type));
      if (found != null) return found;
    }
    for (final fragment in _index.fragments.values) {
      final on = fragment.typeCondition.on.name.value;
      final found = search(fragment.selectionSet, on);
      if (found != null) return found;
    }
    return null;
  }

  String _rootType(OperationType type) =>
      _index.rootTypes[type] ??
      switch (type) {
        OperationType.query => 'Query',
        OperationType.mutation => 'Mutation',
        OperationType.subscription => 'Subscription',
      };
}

class _Index extends RecursiveVisitor {
  final Map<String, NameNode> typeNames = {};
  final Map<String, String> fieldTypes = {};
  final Map<OperationType, String> rootTypes = {};
  final Map<String, FragmentDefinitionNode> fragments = {};
  final List<OperationDefinitionNode> operations = [];
  final List<FragmentSpreadNode> spreads = [];

  Iterable<String> spreadsIn(FragmentDefinitionNode? fragment) {
    if (fragment == null) return const [];
    final index = _Index();
    fragment.selectionSet.accept(index);
    return index.spreads.map((s) => s.name.value);
  }

  static String _named(TypeNode type) => switch (type) {
    ListTypeNode(:final type) => _named(type),
    NamedTypeNode(:final name) => name.value,
    _ => '',
  };

  void _fields(String parent, List<FieldDefinitionNode> fields) {
    for (final field in fields) {
      fieldTypes['$parent.${field.name.value}'] = _named(field.type);
    }
  }

  @override
  void visitNamedTypeNode(NamedTypeNode node) {
    typeNames.putIfAbsent(node.name.value, () => node.name);
    super.visitNamedTypeNode(node);
  }

  @override
  void visitObjectTypeDefinitionNode(ObjectTypeDefinitionNode node) {
    _fields(node.name.value, node.fields);
    super.visitObjectTypeDefinitionNode(node);
  }

  @override
  void visitInterfaceTypeDefinitionNode(InterfaceTypeDefinitionNode node) {
    _fields(node.name.value, node.fields);
    super.visitInterfaceTypeDefinitionNode(node);
  }

  @override
  void visitOperationTypeDefinitionNode(OperationTypeDefinitionNode node) {
    rootTypes[node.operation] = node.type.name.value;
    super.visitOperationTypeDefinitionNode(node);
  }

  @override
  void visitOperationDefinitionNode(OperationDefinitionNode node) {
    operations.add(node);
    super.visitOperationDefinitionNode(node);
  }

  @override
  void visitFragmentDefinitionNode(FragmentDefinitionNode node) {
    fragments.putIfAbsent(node.name.value, () => node);
    super.visitFragmentDefinitionNode(node);
  }

  @override
  void visitFragmentSpreadNode(FragmentSpreadNode node) {
    spreads.add(node);
    super.visitFragmentSpreadNode(node);
  }
}
