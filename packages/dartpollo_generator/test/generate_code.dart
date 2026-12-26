import 'package:build/build.dart';
import 'package:build_test/build_test.dart';
import 'package:dartpollo_generator/builder.dart';
import 'package:test/test.dart';

/// The library that the builder writes for one operation file.
/// [mapping] adds options to the schema mapping, and [options] to the top level.
/// [assets] adds files.
Future<String> generateCode({
  required String schema,
  required String query,
  Map<String, Object> mapping = const {},
  Map<String, Object> options = const {},
  Map<String, String> assets = const {},
}) async {
  late String code;
  await testBuilder(
    graphQLQueryBuilder(
      BuilderOptions({
        ...options,
        'schema_mapping': [
          {
            'schema': 'api.schema.graphql',
            'queries_glob': 'queries/**.graphql',
            ...mapping,
          },
        ],
      }),
    ),
    {
      'a|api.schema.graphql': schema,
      'a|queries/query.graphql': query,
      ...assets,
    },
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
