import 'package:test/test.dart';

import '../../generate_code.dart';

void main() {
  test('an enum field of an input keeps its GraphQL name as text', () async {
    final code = await generateCode(
      schema: '''
        type Query { a(i: I): Int }
        enum Role { RED }
        input I {
          user_role: Role
          new: Role!
          user_roles: [Role]
          role: Role
        }
      ''',
      query: r'query Q($i: I) { a(i: $i) }',
      mapping: {'convert_enum_to_string': true},
    );
    final input = declaration(code, 'I');
    expect(input, contains("@JsonKey(name: 'user_role') String? userRole;"));
    expect(input, contains(r"@JsonKey(name: 'new') late String kw$new;"));
    expect(
      input,
      contains("@JsonKey(name: 'user_roles') List<String?>? userRoles;"),
    );
    expect(input, isNot(contains("name: 'role'")));
  });
}
