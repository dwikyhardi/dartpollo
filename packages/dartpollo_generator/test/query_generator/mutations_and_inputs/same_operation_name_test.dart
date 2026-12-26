import 'package:test/test.dart';

import '../../generate_code.dart';

const _schema = '''
  type Query { f(a: Int): Int }
  type Mutation { f(a: Int): Int }
''';

void main() {
  test('a query and a mutation with the same name have their own '
      'arguments', () async {
    final code = await generateCode(
      schema: _schema,
      query: r'mutation Foo($b: Int) { f(a: $b) }',
      assets: {'a|queries/second.graphql': r'query Foo($a: Int) { f(a: $a) }'},
    );
    expect(declaration(code, 'FooArguments'), contains('final int? a;'));
    expect(
      declaration(code, 'FooMutationArguments'),
      allOf(
        contains('final int? b;'),
        contains(r'_$FooMutationArgumentsFromJson(json)'),
        contains(r'_$FooMutationArgumentsToJson(this)'),
      ),
    );
    expect(
      code,
      contains(r'extends GraphQLQuery<Foo$Mutation, FooMutationArguments>'),
    );
    expect(code, contains('final FooMutationArguments variables;'));
    expect(code, contains(r'extends GraphQLQuery<Foo$Query, FooArguments>'));
  });

  test('the name stays when only one of them has arguments', () async {
    final code = await generateCode(
      schema: _schema,
      query: r'query Foo { f } mutation Foo($a: Int) { f(a: $a) }',
    );
    expect(code, contains('class FooArguments '));
    expect(code, isNot(contains('FooMutationArguments')));
  });
}
