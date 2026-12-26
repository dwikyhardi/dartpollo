import 'package:test/test.dart';

import '../../generate_code.dart';

Future<String> _generate({required bool convertEnumToString}) => generateCode(
  schema: '''
    type Query {
      nested(i: I, v: [[Color!]!], w: [Color!]): [[Color]]
      deep: [[[Color!]!]]!
      plain: [Color!]!
      optional: [Color]!
    }
    enum Color { RED }
    input I { input: [[Color!]!] plain: [Color!] }
  ''',
  query: r'''
    query Q($i: I, $v: [[Color!]!], $w: [Color!]) {
      nested(i: $i, v: $v, w: $w) deep plain optional
    }
  ''',
  mapping: {'convert_enum_to_string': convertEnumToString},
);

void main() {
  test('a nested list of an enum has an unknown value', () async {
    final code = await _generate(convertEnumToString: false);
    const unknown = '@JsonKey(unknownEnumValue: Color.unknown)';
    final result = declaration(code, r'Q$Query');
    expect(result, contains('$unknown List<List<Color?>?>? nested;'));
    expect(result, contains('$unknown late List<List<List<Color>>?> deep;'));
    expect(
      declaration(code, 'I'),
      contains('$unknown List<List<Color>>? input;'),
    );
  });

  test('a nested list of an enum keeps its depth as text', () async {
    final code = await _generate(convertEnumToString: true);
    final result = declaration(code, r'Q$Query');
    expect(result, contains('\nList<List<String?>?>? nested;'));
    expect(result, contains('late List<List<List<String>>?> deep;'));
    expect(result, contains('late List<String> plain;'));
    expect(result, contains('late List<String?> optional;'));
    final input = declaration(code, 'I');
    expect(input, contains('\nList<List<String>>? input;'));
    expect(input, contains('\nList<String>? plain;'));
    final arguments = declaration(code, 'QArguments');
    expect(arguments, contains('final List<List<String>>? v;'));
    expect(arguments, contains('final List<String>? w;'));
  });
}
