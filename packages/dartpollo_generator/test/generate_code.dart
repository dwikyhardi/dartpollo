import 'package:build/build.dart';
import 'package:build_test/build_test.dart';
import 'package:dartpollo_generator/builder.dart';
import 'package:test/test.dart';

/// The library that the builder writes for one operation file.
/// [mapping] adds options to the schema mapping.
Future<String> generateCode({
  required String schema,
  required String query,
  Map<String, Object> mapping = const {},
}) async {
  late String code;
  await testBuilder(
    graphQLQueryBuilder(
      BuilderOptions({
        'schema_mapping': [
          {
            'schema': 'api.schema.graphql',
            'queries_glob': 'queries/**.graphql',
            ...mapping,
          },
        ],
      }),
    ),
    {'a|api.schema.graphql': schema, 'a|queries/query.graphql': query},
    outputs: {
      'a|lib/__generated__/**.graphql.dart': decodedMatches(
        predicate<String>((text) {
          code = text;
          return true;
        }),
      ),
    },
  );
  return code;
}

/// The class or mixin [name] in [code], up to the next one.
String declaration(String code, String name) => code
    .split(RegExp(r'(?=@JsonSerializable|\bmixin )'))
    .singleWhere(
      (part) => RegExp(
        '(class|mixin) ${RegExp.escape(name)} ',
      ).hasMatch(part.split('{').first),
      orElse: () => fail('No $name in:\n$code'),
    );
