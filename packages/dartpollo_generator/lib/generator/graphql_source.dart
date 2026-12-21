import 'package:gql/ast.dart';
import 'package:gql/language.dart' as lang;

/// Parses GraphQL [source] like `parseString` of `package:gql`, but gives
/// text the value the GraphQL spec gives it. See [repairStrings].
DocumentNode parseGraphQL(String source, {String? url}) =>
    lang.parseString(repairStrings(source), url: url);

/// Rewrites the text in [source] that `package:gql` 1.0.1 reads wrong, so it
/// reads the value the GraphQL spec gives it:
///
/// - gql decodes `\uXXXX` after the other escapes, so `"\\u0041"` gives `A`
///   instead of `\u0041`. An escaped backslash becomes `\u005C`, which gql
///   decodes in the same step as the other Unicode escapes.
/// - gql removes the common indentation of a block string from its first line
///   too, although that line has none. Adding the same indentation to the
///   first line cancels this out. `dartpollo_mock` does the same.
///
/// The rewrite keeps every line break, so errors keep their line numbers.
String repairStrings(String source) {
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
          copied = i + 3;
        }
      }
    } else if (unit == 0x22) {
      final text = source.substring(i, end);
      if (text.contains(r'\\')) {
        result
          ..write(source.substring(copied, i))
          ..write(
            text.replaceAllMapped(
              _escape,
              (match) => match[0] == r'\\' ? r'\u005C' : match[0]!,
            ),
          );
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
