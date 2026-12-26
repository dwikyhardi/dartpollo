import 'package:gql/ast.dart';
import 'package:gql/language.dart' as lang;
import 'package:source_span/source_span.dart';

/// Parses GraphQL [source] like `parseString` of `package:gql`, but gives
/// text the value the GraphQL spec gives it. See [_repairStrings].
///
/// Twin of `parseGraphQL` in dartpollo_generator: keep the two in step.
DocumentNode parseGraphQL(String source, {String? url}) {
  final added = <(int, int)>[];
  final text = _repairStrings(source, added);
  return lang.parse(
    added.isEmpty
        ? SourceFile.fromString(text, url: url)
        : _RepairedFile(text, added, url: url),
  );
}

/// A file with repaired strings, whose columns are those of the source.
class _RepairedFile extends SourceFile {
  _RepairedFile(super.text, List<(int, int)> added, {super.url})
    : super.fromString() {
    var total = 0;
    for (final (end, length) in added) {
      _ends.add(end);
      _totals.add(total += length);
    }
  }

  /// Where added characters end, and how many were added up to there.
  final List<int> _ends = [];
  final List<int> _totals = [0];

  int _addedBefore(int offset) => _totals[_countUpTo(_ends, offset)];

  @override
  int getColumn(int offset, {int? line}) {
    final column = super.getColumn(offset, line: line);
    return column - _addedBefore(offset) + _addedBefore(offset - column);
  }
}

/// The start of the token that is [count] tokens before the one at [location].
FileLocation tokenBefore(FileLocation location, int count) {
  final file = location.file;
  final tokens = _tokensOf[file] ??= _readTokens(file.getText(0));
  final index = _countUpTo(tokens, location.offset) - 1 - count;
  return index < 0 ? location : file.location(tokens[index]);
}

// The nodes that gql makes have no position, only the names in them.
final Expando<List<int>> _tokensOf = Expando();

/// The positions where the tokens of [source] start.
List<int> _readTokens(String source) {
  final starts = <int>[];
  var i = 0;
  while (i < source.length) {
    final unit = source.codeUnitAt(i);
    if (unit == 0x22 || unit == 0x23) {
      if (unit == 0x22) starts.add(i);
      i = _skip(source, i);
    } else if (_token.matchAsPrefix(source, i) case final token?) {
      starts.add(i);
      i = token.end;
    } else {
      i++;
    }
  }
  return starts;
}

/// How many of the [sorted] numbers are not above [limit].
int _countUpTo(List<int> sorted, int limit) {
  var low = 0;
  var high = sorted.length;
  while (low < high) {
    final middle = (low + high) ~/ 2;
    if (sorted[middle] <= limit) {
      low = middle + 1;
    } else {
      high = middle;
    }
  }
  return low;
}

/// Rewrites the text in [source] that `package:gql` 1.0.1 reads wrong, so it
/// reads the value the GraphQL spec gives it:
///
/// - gql decodes `\uXXXX` after the other escapes, so `"\\u0041"` gives `A`
///   instead of `\u0041`. An escaped backslash becomes `\u005C`, which gql
///   decodes in the same step as the other Unicode escapes.
/// - gql removes the common indentation of a block string from its first line
///   too, although that line has none. Adding the same indentation to the
///   first line cancels this out.
///
/// The rewrite keeps every line break, so errors keep their line numbers. Each
/// place in the result where [added] characters end is put in that list with
/// their number.
String _repairStrings(String source, List<(int, int)> added) {
  if (!source.contains(r'\\') && !source.contains('"""')) return source;
  final result = StringBuffer();
  var copied = 0;
  var i = 0;
  while (i < source.length) {
    final unit = source.codeUnitAt(i);
    if (unit != 0x22 && unit != 0x23) {
      i++;
      continue;
    }
    final end = _skip(source, i);
    if (source.startsWith('"""', i)) {
      if (end - i >= 6) {
        final lines = source.substring(i + 3, end - 3).split(_lineBreak);
        int? common;
        for (final line in lines.skip(1)) {
          final indent = _indent(line);
          if (indent < line.length && (common == null || indent < common)) {
            common = indent;
          }
        }
        if (common != null && common > 0) {
          result
            ..write(source.substring(copied, i + 3))
            ..write(' ' * common);
          added.add((result.length, common));
          copied = i + 3;
        }
      }
    } else if (unit == 0x22) {
      final text = source.substring(i, end);
      if (text.contains(r'\\')) {
        result.write(source.substring(copied, i));
        var copiedText = 0;
        for (final match in _escape.allMatches(text)) {
          if (match[0] != r'\\') continue;
          result
            ..write(text.substring(copiedText, match.start))
            ..write(r'\u005C');
          added.add((result.length, 4));
          copiedText = match.end;
        }
        result.write(text.substring(copiedText));
        copied = end;
      }
    }
    i = end;
  }
  result.write(source.substring(copied));
  return result.toString();
}

/// The position after the string or comment that starts at [start].
int _skip(String source, int start) {
  if (source.codeUnitAt(start) == 0x23) {
    final end = source.indexOf(_lineBreak, start);
    return end < 0 ? source.length : end;
  }
  final block = source.startsWith('"""', start);
  var i = start + (block ? 3 : 1);
  while (i < source.length) {
    if (block) {
      if (source.startsWith('"""', i)) return i + 3;
      i += source.startsWith(r'\"""', i) ? 4 : 1;
    } else {
      final unit = source.codeUnitAt(i);
      if (unit == 0x22) return i + 1;
      if (unit == 0x0a || unit == 0x0d) return i;
      i += unit == 0x5c ? 2 : 1;
    }
  }
  return source.length;
}

/// The number of spaces and tabs at the start of [line].
int _indent(String line) {
  var i = 0;
  while (i < line.length && (line[i] == ' ' || line[i] == '\t')) {
    i++;
  }
  return i;
}

final _lineBreak = RegExp(r'\r\n|[\n\r]');
final _escape = RegExp(r'\\.');
final _token = RegExp(r'\.\.\.|\w+|[^\s,\uFEFF]');
