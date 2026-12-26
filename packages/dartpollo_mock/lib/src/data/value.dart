import 'dart:math' as math;

import 'hash.dart';
import 'samples.dart';

/// What a custom value can use. See [MockValue.custom].
class MockField {
  const MockField({
    required this.typeName,
    required this.fieldName,
    required this.id,
    required this.args,
    required this.draw,
  });

  /// The object type, such as `User`.
  final String typeName;

  final String fieldName;

  /// The ID of the object, or a fixed text for an object without an ID.
  final String id;

  final Map<String, Object?> args;

  /// Repeatable numbers for this field of this object.
  final Draw draw;
}

/// A rule that gives a different value to each object.
///
/// Use a plain value instead, such as `'Ada'` or `42`, when every object gets
/// the same one. In YAML each rule is a map with one key: `$oneOf`,
/// `$between`, `$pattern` or `$like`.
sealed class MockValue {
  const MockValue();

  /// One of [options].
  const factory MockValue.oneOf(List<Object?> options) = OneOfValue;

  /// A number from [min] up to and including [max]. Whole when both are whole.
  const factory MockValue.between(num min, num max) = BetweenValue;

  /// Text in which every `#` becomes a digit and every `?` a letter.
  const factory MockValue.pattern(String pattern) = PatternValue;

  /// A known kind of value, such as `email` or `price`. [kindNames] lists all.
  const factory MockValue.like(String kind) = LikeValue;

  /// The result of a Dart function. It may return a plain value, a map for an
  /// object, a list, or null. Throw a `FieldFailure` to return an error.
  const factory MockValue.custom(Object? Function(MockField field) create) =
      CustomValue;

  /// The kinds [MockValue.like] accepts.
  static Iterable<String> get kindNames => kinds.keys;
}

final class OneOfValue extends MockValue {
  const OneOfValue(this.options);

  final List<Object?> options;
}

final class BetweenValue extends MockValue {
  const BetweenValue(this.min, this.max);

  final num min;
  final num max;

  num from(Draw draw) {
    if (min is int && max is int) {
      return draw.between(min as int, max as int);
    }
    final value = min + (max - min) * draw.fraction();
    // Two decimals would leave only a few values in a small range.
    if (max - min >= 1) {
      final short = double.parse(value.toStringAsFixed(2));
      if (short >= min && short <= max) return short;
    }
    final digits = math.max(2, math.max(_decimals(min), _decimals(max)));
    // A double can have more digits than toStringAsFixed takes.
    return double.parse(
      value.toStringAsFixed(math.min(20, digits)),
    ).clamp(min.toDouble(), max.toDouble());
  }

  /// The digits after the point, such as 3 for 0.001 and 7 for 1e-7.
  static int _decimals(num value) {
    final [digits, ...exponent] = '$value'.split('e');
    final point = digits.indexOf('.');
    return (point < 0 ? 0 : digits.length - point - 1) -
        (exponent.isEmpty ? 0 : int.parse(exponent.single));
  }
}

final class PatternValue extends MockValue {
  const PatternValue(this.pattern);

  final String pattern;

  String from(Draw draw) => pattern.replaceAllMapped(
    RegExp('[#?]'),
    (m) => m[0] == '#'
        ? '${draw.below(10)}'
        : String.fromCharCode(0x61 + draw.below(26)),
  );
}

final class LikeValue extends MockValue {
  const LikeValue(this.kind);

  final String kind;
}

final class CustomValue extends MockValue {
  const CustomValue(this.create);

  final Object? Function(MockField field) create;
}
