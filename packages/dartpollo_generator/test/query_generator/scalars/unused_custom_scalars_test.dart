import 'package:dartpollo_generator/generator/data/data.dart';
import 'package:test/test.dart';

import '../../helpers.dart';

void main() {
  group('On unused custom scalars', () {
    test(
      'They will not throw if not configured and unused',
      () => testGenerator(
        query: 'query query { a }',
        schema: r'''
            scalar MyUuid
            scalar OtherScalar
            
            schema {
              query: SomeObject
            }
            
            type SomeObject {
              a: MyUuid
              b: OtherScalar
            }
          ''',
        libraryDefinition: libraryDefinition,
        generatedFile: generatedFile,
        builderOptionsMap: {
          'scalar_mapping': [
            {
              'graphql_type': 'MyUuid',
              'dart_type': 'String',
            },
          ],
        },
      ),
    );
  });
}

final LibraryDefinition libraryDefinition = LibraryDefinition(
  basename: r'**.graphql',
  queries: [
    QueryDefinition(
      name: QueryName(name: r'Query$_SomeObject'),
      operationName: r'query',
      classes: [
        ClassDefinition(
          name: ClassName(name: r'Query$_SomeObject'),
          properties: [
            ClassProperty(
              type: DartTypeName(name: r'String'),
              name: const ClassPropertyName(name: r'a'),
            ),
          ],
          typeNameField: const ClassPropertyName(name: r'__typename'),
        ),
      ],
    ),
  ],
);

const generatedFile = r'''// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

// dart format off
import 'package:equatable/equatable.dart';import 'package:gql/ast.dart';import 'package:json_annotation/json_annotation.dart';part '**.graphql.g.dart';@JsonSerializable(explicitToJson: true) class Query$SomeObject extends JsonSerializable with EquatableMixin {Query$SomeObject();

factory Query$SomeObject.fromJson(Map<String, dynamic> json) => _$Query$SomeObjectFromJson(json);

String? a;

@override List<Object?> get props => [a];

@override Map<String, dynamic> toJson() => _$Query$SomeObjectToJson(this);

}
''';
