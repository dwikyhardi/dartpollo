import 'package:test/test.dart';

import '../../helpers.dart';

void main() {
  group('On scalars', () {
    group('On custom scalars', () {
      test(
        'If they can be converted to a simple dart class',
        () => testGenerator(
          query: 'query query { a, b }',
          schema: r'''
            scalar MyUuid
            scalar Json
            
            schema {
              query: SomeObject
            }
            
            type SomeObject {
              a: MyUuid
              b: Json
            }
          ''',
          generatedFile: generatedFile,
          builderOptionsMap: {
            'scalar_mapping': [
              {
                'graphql_type': 'MyUuid',
                'dart_type': 'String',
              },
              {
                'graphql_type': 'Json',
                'dart_type': 'Map<String, dynamic>',
              },
            ],
          },
        ),
      );
    });

    test(
      'When they need custom parser functions',
      () => testGenerator(
        query: 'query query { a }',
        schema: r'''
          scalar MyUuid

          schema {
            query: SomeObject
          }

          type SomeObject {
            a: MyUuid
          }
        ''',
        generatedFile: generatedFileWithCustomParserFns,
        builderOptionsMap: {
          'scalar_mapping': [
            {
              'graphql_type': 'MyUuid',
              'custom_parser_import': 'package:example/src/custom_parser.dart',
              'dart_type': 'MyDartUuid',
            },
          ],
        },
      ),
    );

    test(
      'When they need custom imports',
      () => testGenerator(
        query: 'query query { a, b, c, d, e, f }',
        schema: r'''
          scalar MyUuid

          schema {
            query: SomeObject
          }

          type SomeObject {
            a: MyUuid
            b: MyUuid!
            c: [MyUuid!]!
            d: [MyUuid]
            e: [MyUuid]!
            f: [MyUuid!]
          }
        ''',
        generatedFile: generatedFileWithCustomImports,
        builderOptionsMap: {
          'scalar_mapping': [
            {
              'graphql_type': 'MyUuid',
              'custom_parser_import': 'package:example/src/custom_parser.dart',
              'dart_type': {
                'name': 'MyUuid',
                'imports': ['package:uuid/uuid.dart'],
              },
            },
          ],
        },
      ),
    );
  });
}

const generatedFile = r'''// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

// dart format off
import 'package:equatable/equatable.dart';import 'package:gql/ast.dart';import 'package:json_annotation/json_annotation.dart';part '**.graphql.g.dart';@JsonSerializable(explicitToJson: true) class Query$SomeObject extends JsonSerializable with EquatableMixin {Query$SomeObject();

factory Query$SomeObject.fromJson(Map<String, dynamic> json) => _$Query$SomeObjectFromJson(json);

String? a;

Map<String, dynamic>? b;

@override List<Object?> get props => [a, b];

@override Map<String, dynamic> toJson() => _$Query$SomeObjectToJson(this);

}
''';

const generatedFileWithCustomParserFns =
    r'''// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

// dart format off
import 'package:equatable/equatable.dart';import 'package:example/src/custom_parser.dart';import 'package:gql/ast.dart';import 'package:json_annotation/json_annotation.dart';part '**.graphql.g.dart';@JsonSerializable(explicitToJson: true) class Query$SomeObject extends JsonSerializable with EquatableMixin {Query$SomeObject();

factory Query$SomeObject.fromJson(Map<String, dynamic> json) => _$Query$SomeObjectFromJson(json);

@JsonKey(fromJson: fromGraphQLMyUuidNullableToDartMyDartUuidNullable, toJson: fromDartMyDartUuidNullableToGraphQLMyUuidNullable) MyDartUuid? a;

@override List<Object?> get props => [a];

@override Map<String, dynamic> toJson() => _$Query$SomeObjectToJson(this);

}
''';

const generatedFileWithCustomImports =
    r'''// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

// dart format off
import 'package:equatable/equatable.dart';import 'package:example/src/custom_parser.dart';import 'package:gql/ast.dart';import 'package:json_annotation/json_annotation.dart';import 'package:uuid/uuid.dart';part '**.graphql.g.dart';@JsonSerializable(explicitToJson: true) class Query$SomeObject extends JsonSerializable with EquatableMixin {Query$SomeObject();

factory Query$SomeObject.fromJson(Map<String, dynamic> json) => _$Query$SomeObjectFromJson(json);

@JsonKey(fromJson: fromGraphQLMyUuidNullableToDartMyUuidNullable, toJson: fromDartMyUuidNullableToGraphQLMyUuidNullable) MyUuid? a;

@JsonKey(fromJson: fromGraphQLMyUuidToDartMyUuid, toJson: fromDartMyUuidToGraphQLMyUuid) late MyUuid b;

@JsonKey(fromJson: fromGraphQLListMyUuidToDartListMyUuid, toJson: fromDartListMyUuidToGraphQLListMyUuid) late List<MyUuid> c;

@JsonKey(fromJson: fromGraphQLListNullableMyUuidNullableToDartListNullableMyUuidNullable, toJson: fromDartListNullableMyUuidNullableToGraphQLListNullableMyUuidNullable) List<MyUuid?>? d;

@JsonKey(fromJson: fromGraphQLListMyUuidNullableToDartListMyUuidNullable, toJson: fromDartListMyUuidNullableToGraphQLListMyUuidNullable) late List<MyUuid?> e;

@JsonKey(fromJson: fromGraphQLListNullableMyUuidToDartListNullableMyUuid, toJson: fromDartListNullableMyUuidToGraphQLListNullableMyUuid) List<MyUuid>? f;

@override List<Object?> get props => [a, b, c, d, e, f];

@override Map<String, dynamic> toJson() => _$Query$SomeObjectToJson(this);

}
''';
