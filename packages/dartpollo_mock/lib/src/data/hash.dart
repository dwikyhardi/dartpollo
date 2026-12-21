/// Repeatable numbers for the generated data.
///
/// Every value comes from a hash of the seed and the place it belongs to, not
/// from a running generator. So a value does not depend on what was asked
/// before it. Only 32-bit numbers are used, which gives the same results in
/// the Dart VM and in JavaScript.
library;

/// 32-bit multiplication that stays exact where integers are doubles.
int _multiply(int a, int b) {
  final low = (a & 0xffff) * b;
  final high = ((a >>> 16) * b) & 0xffff;
  return (low + high * 0x10000) & 0xffffffff;
}

/// Adds [value] to the hash [seed].
int mix(int seed, int value) {
  var h = (seed ^ value) & 0xffffffff;
  h = _multiply(h ^ (h >>> 16), 0x85ebca6b);
  h = _multiply(h ^ (h >>> 13), 0xc2b2ae35);
  h ^= h >>> 16;
  return (h + 0x9e3779b9) & 0xffffffff;
}

/// Adds [text] to the hash [seed].
int mixText(int seed, String text) {
  var h = (seed ^ 0x811c9dc5) & 0xffffffff;
  for (var i = 0; i < text.length; i++) {
    h = _multiply(h ^ text.codeUnitAt(i), 0x01000193);
  }
  return mix(h, text.length);
}

/// A short series of numbers that always starts the same for one [seed].
class Draw {
  Draw(int seed) : _state = mix(seed, 0x5bd1e995);

  int _state;

  int _next() => _state = mix(_state, 0x6d2b79f5);

  /// A number from 0 up to but not including [max].
  int below(int max) => max <= 1 ? 0 : _next() % max;

  /// A number from [min] up to and including [max].
  int between(int min, int max) =>
      max <= min ? min : min + (fraction() * (max - min + 1)).floor();

  /// A number from 0 up to but not including 1.
  double fraction() => _next() / 0x100000000;

  bool chance(double share) => fraction() < share;

  T pick<T>(List<T> options) => options[below(options.length)];

  String digits(int count) => [
    for (var i = 0; i < count; i++) below(10),
  ].join();

  String hex(int count) => [
    for (var i = 0; i < count; i++) below(16).toRadixString(16),
  ].join();
}
