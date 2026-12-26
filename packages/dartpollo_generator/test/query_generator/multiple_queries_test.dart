import 'package:dartpollo_generator/generator/data/data.dart';
import 'package:test/test.dart';

import '../helpers.dart';

void main() {
  group('On multiple queries', () {
    test(
      'Header and part should only be included once',
      () => testGenerator(
        query: r'query some_query { s, i }',
        schema: r'''
            schema {
              query: SomeObject
            }
            
            type SomeObject {
              s: String
              i: Int
            }
          ''',
        libraryDefinition: libraryDefinition,
        generatedFile: generatedFile,
        sourceAssetsMap: {
          'a|queries/another_query.graphql': 'query another_query { s }',
        },
      ),
    );
  });
}

final LibraryDefinition libraryDefinition = LibraryDefinition(
  basename: r'**.graphql',
  queries: [
    QueryDefinition(
      name: QueryName(name: r'SomeQuery$_SomeObject'),
      operationName: r'some_query',
      classes: [
        ClassDefinition(
          name: ClassName(name: r'SomeQuery$_SomeObject'),
          properties: [
            ClassProperty(
              type: DartTypeName(name: r'String'),
              name: const ClassPropertyName(name: r's'),
            ),
            ClassProperty(
              type: DartTypeName(name: r'int'),
              name: const ClassPropertyName(name: r'i'),
            ),
          ],
          typeNameField: const ClassPropertyName(name: r'__typename'),
        ),
      ],
    ),
    QueryDefinition(
      name: QueryName(name: r'AnotherQuery$_SomeObject'),
      operationName: r'another_query',
      classes: [
        ClassDefinition(
          name: ClassName(name: r'AnotherQuery$_SomeObject'),
          properties: [
            ClassProperty(
              type: DartTypeName(name: r'String'),
              name: const ClassPropertyName(name: r's'),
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
import 'package:equatable/equatable.dart';import 'package:gql/ast.dart';import 'package:json_annotation/json_annotation.dart';part '**.graphql.g.dart';@JsonSerializable(explicitToJson: true) class AnotherQuery$SomeObject extends JsonSerializable with EquatableMixin {AnotherQuery$SomeObject();

factory AnotherQuery$SomeObject.fromJson(Map<String, dynamic> json) => _$AnotherQuery$SomeObjectFromJson(json);

String? s;

@override List<Object?> get props => [s];

@override Map<String, dynamic> toJson() => _$AnotherQuery$SomeObjectToJson(this);

}
@JsonSerializable(explicitToJson: true) class SomeQuery$SomeObject extends JsonSerializable with EquatableMixin {SomeQuery$SomeObject();

factory SomeQuery$SomeObject.fromJson(Map<String, dynamic> json) => _$SomeQuery$SomeObjectFromJson(json);

String? s;

int? i;

@override List<Object?> get props => [s, i];

@override Map<String, dynamic> toJson() => _$SomeQuery$SomeObjectToJson(this);

}
''';
