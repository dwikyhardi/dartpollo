/// How deep untrusted operations and JSON may nest. Parsers and the checks
/// that follow fragments are recursive, so this keeps their stack small.
const maxNesting = 200;

/// The deepest `{`, `[` and `(` nesting in GraphQL or JSON [source].
///
/// Parsers are recursive, so this is checked before parsing untrusted input.
int nestingOf(String source) {
  var depth = 0;
  var deepest = 0;
  var i = 0;
  while (i < source.length) {
    switch (source.codeUnitAt(i)) {
      case 0x7b || 0x5b || 0x28: // { [ (
        if (++depth > deepest) deepest = depth;
      case 0x7d || 0x5d || 0x29: // } ] )
        depth--;
      case 0x22 || 0x23: // " #
        i = _skip(source, i);
        continue;
    }
    i++;
  }
  return deepest;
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

final _lineBreak = RegExp(r'\r\n|[\n\r]');

/// Works around `package:gql` 1.0.1, which removes the common indentation of a
/// block string from its first line too, although that line has none. Adding
/// the same indentation to the first line cancels this out.
String repairBlockStrings(String source) {
  if (!source.contains('"""')) return source;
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
    if (source.startsWith('"""', i) && end - i >= 6) {
      final lines = source.substring(i + 3, end - 3).split(_lineBreak);
      int? common;
      for (final line in lines.skip(1)) {
        final indent = line.length - line.trimLeft().length;
        if (indent < line.length && (common == null || indent < common)) {
          common = indent;
        }
      }
      if (common != null && common > 0 && lines.first.trim().isNotEmpty) {
        result
          ..write(source.substring(copied, i + 3))
          ..write(' ' * common);
        copied = i + 3;
      }
    }
    i = end;
  }
  result.write(source.substring(copied));
  return result.toString();
}
