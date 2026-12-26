import 'package:dartpollo_generator/generator/data/data.dart';
import 'package:test/test.dart';

import '../../helpers.dart';

void main() {
  group('On fragments', () {
    test(
      'Fragments will have their own classes',
      () => testGenerator(
        query: r'''
          fragment myFragment on SomeObject { 
            s, i 
          }
          
          query some_query { 
            ...myFragment 
          }
        ''',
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
          mixins: [FragmentName(name: r'MyFragmentMixin')],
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
}@JsonSerializable(explicitToJson: true) class SomeQuery$SomeObject extends JsonSerializable with EquatableMixin,MyFragmentMixin {SomeQuery$SomeObject();

factory SomeQuery$SomeObject.fromJson(Map<String, dynamic> json) => _$SomeQuery$SomeObjectFromJson(json);

@override List<Object?> get props => [s, i];

@override Map<String, dynamic> toJson() => _$SomeQuery$SomeObjectToJson(this);

}
''';
