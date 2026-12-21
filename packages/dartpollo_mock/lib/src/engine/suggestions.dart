import 'dart:math' as math;

/// ` Did you mean "a" or "b"?`, or an empty string when nothing is close.
String didYouMean(List<String> suggestions, [String? hint]) {
  if (suggestions.isEmpty) return '';
  final quoted = [for (final s in suggestions.take(5)) '"$s"'];
  final list = switch (quoted.length) {
    1 => quoted.first,
    2 => quoted.join(' or '),
    _ => '${quoted.take(quoted.length - 1).join(', ')}, or ${quoted.last}',
  };
  return ' Did you mean ${hint == null ? '' : '$hint '}$list?';
}

/// The [options] that [input] could be a misspelling of, closest first.
List<String> suggest(String input, Iterable<String> options) {
  final threshold = (input.length * 0.4).floor() + 1;
  final distances = <String, int>{};
  for (final option in options) {
    if ((option.length - input.length).abs() > threshold) continue;
    final distance = _distance(input, option);
    if (distance <= threshold) distances[option] = distance;
  }
  return distances.keys.toList()..sort((a, b) {
    final difference = distances[a]! - distances[b]!;
    return difference != 0 ? difference : naturalCompare(a, b);
  });
}

int _distance(String input, String option) {
  if (input == option) return 0;
  final a = input.toLowerCase();
  final b = option.toLowerCase();
  if (a == b) return 1;
  var beforePrevious = <int>[];
  var previous = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final row = [i];
    for (var j = 1; j <= b.length; j++) {
      final cost = a[i - 1] == b[j - 1] ? 0 : 1;
      var cell = math.min(
        math.min(previous[j] + 1, row[j - 1] + 1),
        previous[j - 1] + cost,
      );
      if (i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1]) {
        cell = math.min(cell, beforePrevious[j - 2] + 1);
      }
      row.add(cell);
    }
    beforePrevious = previous;
    previous = row;
  }
  return previous.last;
}

final _chunks = RegExp(r'\d+|\D+');

/// Orders `a2` before `a10`.
int naturalCompare(String a, String b) {
  final left = _chunks.allMatches(a).map((m) => m[0]!).toList();
  final right = _chunks.allMatches(b).map((m) => m[0]!).toList();
  for (var i = 0; i < left.length && i < right.length; i++) {
    final x = int.tryParse(left[i]);
    final y = int.tryParse(right[i]);
    final order = x != null && y != null
        ? x.compareTo(y)
        : left[i].compareTo(right[i]);
    if (order != 0) return order;
  }
  return left.length - right.length;
}
