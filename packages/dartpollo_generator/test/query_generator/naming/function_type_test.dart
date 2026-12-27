import 'package:test/test.dart';

import '../../generate_code.dart';

void main() {
  test('an enum with the name Function', () async {
    final code = await generateCode(
      schema: '''
        type Query { o(i: I): [Function!] }
        enum Function { A }
        input I { function: Function }
      ''',
      query: r'query Q($i: I, $f: Function) { o(i: $i) }',
    );
    const unknown = r'@JsonKey(unknownEnumValue: Kw$Function.unknown)';
    expect(code, contains(r'enum Kw$Function {'));
    expect(code, contains('$unknown List<Kw\$Function>? o;'));
    expect(code, contains('$unknown Kw\$Function? function;'));
    expect(code, contains('$unknown final Kw\$Function? f;'));
  });

  test('an input type with the name Function', () async {
    final code = await generateCode(
      schema: 'type Query { o(i: Function): Int } input Function { a: Int }',
      query: r'query Q($i: Function) { o(i: $i) }',
    );
    expect(code, contains(r'class Kw$Function extends'));
    expect(code, contains(r'final Kw$Function? i;'));
  });

  test('an input type with the name of the mixin Equatable', () async {
    final code = await generateCode(
      schema: 'type Query { o(i: Equatable): Int } input Equatable { a: Int }',
      query: r'query Q($i: Equatable) { o(i: $i) }',
    );
    expect(
      code,
      contains(r'class Kw$Equatable extends JsonSerializable with Equatable'),
    );
    expect(code, contains(r'final Kw$Equatable? i;'));
  });

  test('an object type with the name Function and simple names', () async {
    final code = await generateCode(
      schema: 'type Query { o: Function } type Function { a: Int }',
      query: 'query Q { o { a } }',
      mapping: {'naming_scheme': 'simple'},
    );
    expect(code, contains(r'class Kw$Function extends'));
    expect(code, contains(r'Kw$Function? o;'));
  });

  test('a longer name with Function in it does not change', () async {
    final code = await generateCode(
      schema: 'type Query { o(i: Int): Function } type Function { a: Int }',
      query: r'query Function($i: Int) { o(i: $i) { a } }',
    );
    expect(code, contains(r'class Function$Query$Function extends'));
    expect(code, contains('class FunctionArguments extends'));
    expect(code, contains('class FunctionQuery extends'));
    expect(code, isNot(contains('Kw')));
  });
}
