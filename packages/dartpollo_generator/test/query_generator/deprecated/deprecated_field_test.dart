import 'package:dartpollo_generator/generator/data/data.dart';
import 'package:test/test.dart';

import '../../helpers.dart';

void main() {
  group('On deprecated', () {
    test(
      'Fields can be deprecated',
      () => testGenerator(
        query: query,
        schema: r'''
          schema {
            query: QueryResponse
          }

          type QueryResponse {
            someObject: SomeObject @deprecated(reason: "message")
            someObjects: [SomeObject]
          }

          type SomeObject {
            someField: String
            deprecatedField: String @deprecated(reason: "message 2")
          }
        ''',
        libraryDefinition: libraryDefinition,
        generatedFile: generatedFile,
      ),
    );
  });
}

const query = r'''
  query some_query {
    deprecatedObject: someObject {
      someField
      deprecatedField
    }
    someObjects {
      someField
      deprecatedField
    }
  }
''';

final LibraryDefinition libraryDefinition = LibraryDefinition(
  basename: r'**.graphql',
  queries: [
    QueryDefinition(
      name: QueryName(name: r'SomeQuery$_QueryResponse'),
      operationName: r'some_query',
      classes: [
        ClassDefinition(
          name: ClassName(name: r'SomeQuery$_QueryResponse$_deprecatedObject'),
          properties: [
            ClassProperty(
              type: DartTypeName(name: r'String'),
              name: const ClassPropertyName(name: r'someField'),
            ),
            ClassProperty(
              type: DartTypeName(name: r'String'),
              name: const ClassPropertyName(name: r'deprecatedField'),
              annotations: const [r'''Deprecated('message 2')'''],
            ),
          ],
          typeNameField: const ClassPropertyName(name: r'__typename'),
        ),
        ClassDefinition(
          name: ClassName(name: r'SomeQuery$_QueryResponse$_SomeObject'),
          properties: [
            ClassProperty(
              type: DartTypeName(name: r'String'),
              name: const ClassPropertyName(name: r'someField'),
            ),
            ClassProperty(
              type: DartTypeName(name: r'String'),
              name: const ClassPropertyName(name: r'deprecatedField'),
              annotations: const [r'''Deprecated('message 2')'''],
            ),
          ],
          typeNameField: const ClassPropertyName(name: r'__typename'),
        ),
        ClassDefinition(
          name: ClassName(name: r'SomeQuery$_QueryResponse'),
          properties: [
            ClassProperty(
              type: TypeName(
                name: r'SomeQuery$_QueryResponse$_deprecatedObject',
              ),
              name: const ClassPropertyName(name: r'deprecatedObject'),
              annotations: const [r'''Deprecated('message')'''],
            ),
            ClassProperty(
              type: ListOfTypeName(
                typeName: TypeName(
                  name: r'SomeQuery$_QueryResponse$_SomeObject',
                ),
                isNonNull: false,
              ),
              name: const ClassPropertyName(name: r'someObjects'),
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
import 'package:equatable/equatable.dart';import 'package:gql/ast.dart';import 'package:json_annotation/json_annotation.dart';part '**.graphql.g.dart';@JsonSerializable(explicitToJson: true) class SomeQuery$QueryResponse$DeprecatedObject extends JsonSerializable with EquatableMixin {SomeQuery$QueryResponse$DeprecatedObject();

factory SomeQuery$QueryResponse$DeprecatedObject.fromJson(Map<String, dynamic> json) => _$SomeQuery$QueryResponse$DeprecatedObjectFromJson(json);

String? someField;

@Deprecated('message 2') String? deprecatedField;

@override List<Object?> get props => [someField, deprecatedField];

@override Map<String, dynamic> toJson() => _$SomeQuery$QueryResponse$DeprecatedObjectToJson(this);

}
@JsonSerializable(explicitToJson: true) class SomeQuery$QueryResponse$SomeObject extends JsonSerializable with EquatableMixin {SomeQuery$QueryResponse$SomeObject();

factory SomeQuery$QueryResponse$SomeObject.fromJson(Map<String, dynamic> json) => _$SomeQuery$QueryResponse$SomeObjectFromJson(json);

String? someField;

@Deprecated('message 2') String? deprecatedField;

@override List<Object?> get props => [someField, deprecatedField];

@override Map<String, dynamic> toJson() => _$SomeQuery$QueryResponse$SomeObjectToJson(this);

}
@JsonSerializable(explicitToJson: true) class SomeQuery$QueryResponse extends JsonSerializable with EquatableMixin {SomeQuery$QueryResponse();

factory SomeQuery$QueryResponse.fromJson(Map<String, dynamic> json) => _$SomeQuery$QueryResponseFromJson(json);

@Deprecated('message') SomeQuery$QueryResponse$DeprecatedObject? deprecatedObject;

List<SomeQuery$QueryResponse$SomeObject?>? someObjects;

@override List<Object?> get props => [deprecatedObject, someObjects];

@override Map<String, dynamic> toJson() => _$SomeQuery$QueryResponseToJson(this);

}
''';
