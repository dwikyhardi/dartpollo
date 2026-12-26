import 'package:dartpollo_generator/generator/data/data.dart';
import 'package:test/test.dart';

import '../../helpers.dart';

// While we don't have canonical classes generation, we can leverage class
// deduplication on fragments expansion and use the generated fragment mixin
// as "canonical data" when the fragment is the only selection of the field.
// Example:
// someObject {
//   ...myFragment
// }
void main() {
  test(
    'On multiple reference of same fragment on simple naming',
    () => testGenerator(
      query: r'''
          fragment myFragment on SomeObject {
            s, i
          }

          query some_query {
            someObject {
              ...myFragment
            }
            moreData {
              someObject {
                ...myFragment
              }
            }
          }
        ''',
      schema: r'''
         schema {
            query: QueryResponse
          }

          type QueryResponse {
            someObject: SomeObject
            moreData: MoreData
          }

          type MoreData {
            someObject: SomeObject
          }

          type SomeObject {
            s: String
            i: Int
          }
        ''',
      libraryDefinition: libraryDefinition,
      generatedFile: generatedFile,
      namingScheme: 'simple',
    ),
  );
}

final LibraryDefinition libraryDefinition = LibraryDefinition(
  basename: r'**.graphql',
  queries: [
    QueryDefinition(
      name: QueryName(name: r'SomeQuery$_QueryResponse'),
      operationName: r'some_query',
      classes: [
        ClassDefinition(
          name: ClassName(name: r'SomeObject'),
          mixins: [FragmentName(name: r'MyFragmentMixin')],
          typeNameField: const ClassPropertyName(name: r'__typename'),
        ),
        ClassDefinition(
          name: ClassName(name: r'SomeObject'),
          mixins: [FragmentName(name: r'MyFragmentMixin')],
          typeNameField: const ClassPropertyName(name: r'__typename'),
        ),
        ClassDefinition(
          name: ClassName(name: r'MoreData'),
          properties: [
            ClassProperty(
              type: TypeName(name: r'SomeObject'),
              name: const ClassPropertyName(name: r'someObject'),
            ),
          ],
          typeNameField: const ClassPropertyName(name: r'__typename'),
        ),
        ClassDefinition(
          name: ClassName(name: r'SomeQuery$_QueryResponse'),
          properties: [
            ClassProperty(
              type: TypeName(name: r'SomeObject'),
              name: const ClassPropertyName(name: r'someObject'),
            ),
            ClassProperty(
              type: TypeName(name: r'MoreData'),
              name: const ClassPropertyName(name: r'moreData'),
            ),
          ],
          typeNameField: const ClassPropertyName(name: r'__typename'),
        ),
        FragmentClassDefinition(
          name: FragmentName(name: r'MyFragmentMixin'),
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
import 'package:equatable/equatable.dart';import 'package:gql/ast.dart';import 'package:json_annotation/json_annotation.dart';part '**.graphql.g.dart';mixin MyFragmentMixin {
  String? s;
int? i;
}@JsonSerializable(explicitToJson: true) class SomeObject extends JsonSerializable with EquatableMixin,MyFragmentMixin {SomeObject();

factory SomeObject.fromJson(Map<String, dynamic> json) => _$SomeObjectFromJson(json);

@override List<Object?> get props => [s, i];

@override Map<String, dynamic> toJson() => _$SomeObjectToJson(this);

}
@JsonSerializable(explicitToJson: true) class MoreData extends JsonSerializable with EquatableMixin {MoreData();

factory MoreData.fromJson(Map<String, dynamic> json) => _$MoreDataFromJson(json);

SomeObject? someObject;

@override List<Object?> get props => [someObject];

@override Map<String, dynamic> toJson() => _$MoreDataToJson(this);

}
@JsonSerializable(explicitToJson: true) class SomeQuery$QueryResponse extends JsonSerializable with EquatableMixin {SomeQuery$QueryResponse();

factory SomeQuery$QueryResponse.fromJson(Map<String, dynamic> json) => _$SomeQuery$QueryResponseFromJson(json);

SomeObject? someObject;

MoreData? moreData;

@override List<Object?> get props => [someObject, moreData];

@override Map<String, dynamic> toJson() => _$SomeQuery$QueryResponseToJson(this);

}
''';
