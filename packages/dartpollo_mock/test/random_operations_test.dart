@TestOn('vm')
library;

import 'dart:io';
import 'dart:math';

import 'package:dartpollo_mock/dartpollo_mock.dart';
import 'package:dartpollo_mock/src/engine/schema.dart';
import 'package:test/test.dart';

import 'schema.dart';

/// Sends random valid operations and checks that nothing breaks. Set
/// `MOCK_SCHEMA` to a file and `MOCK_OPERATIONS` to a number to try more.
void main() {
  final path = Platform.environment['MOCK_SCHEMA'];
  final count = int.parse(Platform.environment['MOCK_OPERATIONS'] ?? '400');
  final source = path == null ? shopSchema : File(path).readAsStringSync();

  test(
    'random operations never cause an unexpected error',
    () async {
      final api = MockApi(source);
      final plain = api.link();
      final failing = api.link()
        ..fail(const MockFailure(empty: true, chance: 0.2));
      final problems = <String>{};
      for (var i = 0; i < count; i++) {
        final query = _Writer(api.schema, Random(i)).operation();
        final document = api.read(query);
        expect(document.errors, isEmpty, reason: query);
        for (final mock in [plain, failing]) {
          final result = (await mock.answer(document)).result;
          for (final error in result.errors) {
            final isExpected =
                error.message.contains('no rule for the custom scalar') ||
                error.message.contains('was not found') ||
                error.message.contains('with this ID') ||
                error.message.contains('is not a cursor') ||
                error.message.contains('the limit of this server');
            if (!isExpected) problems.add('${error.message} at ${error.path}');
          }
        }
      }
      expect(problems.take(20), isEmpty);
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );
}

class _Writer {
  _Writer(this.schema, this.random);

  final Schema schema;
  final Random random;

  String operation() {
    final mutation = schema.mutationType;
    final isMutation = mutation != null && random.nextInt(3) == 0;
    final type = isMutation ? mutation : schema.queryType;
    return '${isMutation ? 'mutation' : 'query'} Random '
        '${_selection(type, 4, max: 3)}';
  }

  String _selection(SchemaType type, int depth, {int max = 5}) {
    final parts = ['__typename'];
    final fields = [...type.fields.values]..shuffle(random);
    var alias = 0;
    for (final field in fields.take(max)) {
      final inner = schema.types[field.type.named]!;
      if (inner.isComposite && depth == 0) continue;
      final args = [
        for (final arg in field.args.values)
          if (arg.isRequired || random.nextInt(3) == 0)
            '${arg.name}: ${_value(arg.type, 3)}',
      ];
      parts.add(
        'f${depth}_${alias++}: ${field.name}'
        '${args.isEmpty ? '' : '(${args.join(', ')})'}'
        '${inner.isComposite ? ' ${_selection(inner, depth - 1)}' : ''}',
      );
    }
    if (type.isAbstract && depth > 0) {
      final members = [...schema.possibleTypes(type)]..shuffle(random);
      for (final (index, member) in members.take(2).indexed) {
        // Aliases keep fields of different members from conflicting.
        final fields = [
          for (final f in member.fields.values.take(4))
            if (schema.types[f.type.named]!.isLeaf &&
                f.args.values.every((a) => !a.isRequired))
              'm${index}_${f.name}: ${f.name}',
        ];
        if (fields.isNotEmpty) {
          parts.add('... on $member { ${fields.join(' ')} }');
        }
      }
    }
    return '{ ${parts.join(' ')} }';
  }

  String _value(TypeRef ref, int depth) {
    if (!ref.isNonNull && (depth == 0 || random.nextInt(6) == 0)) return 'null';
    final type = ref.nullable;
    if (type is ListRef) {
      return '[${[for (var i = 0; i < random.nextInt(3); i++) _value(type.of, depth - 1)].join(', ')}]';
    }
    final named = schema.types[ref.named]!;
    switch (named.kind) {
      case TypeKind.enumeration:
        final values = [...named.enumValues.keys];
        return values[random.nextInt(values.length)];
      case TypeKind.inputObject:
        final fields = [...named.inputFields.values];
        if (named.isOneOf) {
          final one = fields[random.nextInt(fields.length)];
          return '{${one.name}: ${_value(NonNullRef(one.type), depth - 1)}}';
        }
        return '{${[
          for (final f in fields)
            if (f.isRequired || depth > 0 && random.nextInt(3) == 0) '${f.name}: ${_value(f.type, depth - 1)}',
        ].join(', ')}}';
      case TypeKind.scalar ||
          TypeKind.object ||
          TypeKind.interface ||
          TypeKind.union:
        return switch (named.name) {
          'Int' => '${random.nextInt(30)}',
          'Float' => '${random.nextInt(30)}.5',
          'Boolean' => '${random.nextBool()}',
          _ =>
            '"${['1', 'User-1', 'Post-3', 'x y', '2026-01-01', ''][random.nextInt(6)]}"',
        };
    }
  }
}
