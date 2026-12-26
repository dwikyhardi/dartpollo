import 'package:test/test.dart';

import '../generate_code.dart';

void main() {
  test('an optimized document has a typed map for an empty object', () async {
    final code = await generateCode(
      schema: '''
        type Query { f(filter: F, list: [F]): Int }
        input F { a: F }
      ''',
      query: 'query Q { f(filter: {a: {}}, list: [{}]) }',
      options: {'optimize_document_nodes': true},
    );
    expect(
      code,
      contains(
        "args: {'filter': {'a': <String, dynamic>{}}, "
        "'list': [<String, dynamic>{}]}",
      ),
    );
  });
}
