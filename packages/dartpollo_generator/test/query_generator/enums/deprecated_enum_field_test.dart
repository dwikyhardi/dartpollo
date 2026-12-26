import 'package:test/test.dart';

import '../../generate_code.dart';

void main() {
  test('a deprecated enum field stays deprecated as text', () async {
    final code = await generateCode(
      schema: '''
        type Query {
          one(i: I): Role @deprecated(reason: "old")
          list: [Role] @deprecated
        }
        enum Role { RED }
        input I { user_role: Role @deprecated }
      ''',
      query: r'query Q($i: I) { one(i: $i) list }',
      mapping: {'convert_enum_to_string': true},
    );
    final result = declaration(code, r'Q$Query');
    expect(result, contains("@Deprecated('old') String? one;"));
    expect(
      result,
      contains("@Deprecated('No longer supported') List<String?>? list;"),
    );
    expect(
      declaration(code, 'I'),
      contains(
        "@JsonKey(name: 'user_role') "
        "@Deprecated('No longer supported') String? userRole;",
      ),
    );
  });
}
