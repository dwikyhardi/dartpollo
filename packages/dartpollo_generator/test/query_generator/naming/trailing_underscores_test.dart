import 'package:test/test.dart';

import '../../generate_code.dart';

void main() {
  test('fields keep all underscores at their end', () async {
    final code = await generateCode(
      schema: 'type Query { foo: Int foo_: Int foo__: Int }',
      query: 'query Q { foo foo_ foo__ }',
    );
    expect(
      declaration(code, r'Q$Query'),
      allOf(
        contains('get props => [foo, foo_, foo__]'),
        contains('int? foo__;'),
      ),
    );
  });
}
