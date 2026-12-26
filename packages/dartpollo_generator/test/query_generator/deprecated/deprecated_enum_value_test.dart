import 'package:dartpollo_generator/generator/data/data.dart';
import 'package:dartpollo_generator/generator/data/enum_value_definition.dart';
import 'package:gql/language.dart';
import 'package:test/test.dart';

import '../../helpers.dart';

void main() {
  group('On deprecated value', () {
    test(
      'Enum values can be deprecated',
      () => testGenerator(
        query: query,
        schema: r'''
          schema {
            query: QueryResponse
          }

          type QueryResponse {
            someValue: StarWarsMovies
          }

          enum StarWarsMovies {
            NEW_HOPE @deprecated(reason: "deprecated movie")
            EMPIRE
            JEDI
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
    someValue
  }
''';

final LibraryDefinition libraryDefinition = LibraryDefinition(
  basename: r'**.graphql',
  queries: [
    QueryDefinition(
      document: parseString(query),
      name: QueryName(name: r'SomeQuery$_QueryResponse'),
      operationName: 'some_query',
      classes: [
        EnumDefinition(
          name: EnumName(name: r'StarWarsMovies'),
          values: [
            EnumValueDefinition(
              name: EnumValueName(name: 'NEW_HOPE'),
              annotations: const [
                r"Deprecated('deprecated movie')",
              ],
            ),
            EnumValueDefinition(
              name: EnumValueName(name: 'EMPIRE'),
            ),
            EnumValueDefinition(
              name: EnumValueName(name: 'JEDI'),
            ),
            EnumValueDefinition(
              name: EnumValueName(name: 'UNKNOWN'),
            ),
          ],
        ),
        ClassDefinition(
          name: ClassName(name: r'SomeQuery$_QueryResponse'),
          properties: [
            ClassProperty(
              type: TypeName(name: r'StarWarsMovies'),
              name: const ClassPropertyName(name: r'someValue'),

              // isOverride: false,
              annotations: const [
                r'JsonKey(unknownEnumValue: StarWarsMovies.unknown)',
              ],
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
import 'package:equatable/equatable.dart';import 'package:gql/ast.dart';import 'package:json_annotation/json_annotation.dart';part '**.graphql.g.dart';@JsonSerializable(explicitToJson: true) class SomeQuery$QueryResponse extends JsonSerializable with EquatableMixin {SomeQuery$QueryResponse();

factory SomeQuery$QueryResponse.fromJson(Map<String, dynamic> json) => _$SomeQuery$QueryResponseFromJson(json);

@JsonKey(unknownEnumValue: StarWarsMovies.unknown) StarWarsMovies? someValue;

@override List<Object?> get props => [someValue];

@override Map<String, dynamic> toJson() => _$SomeQuery$QueryResponseToJson(this);

}
enum StarWarsMovies {
  @Deprecated('deprecated movie') @JsonValue('NEW_HOPE')newHope, @JsonValue('EMPIRE')empire, @JsonValue('JEDI')jedi, @JsonValue('UNKNOWN')unknown, 
}''';
