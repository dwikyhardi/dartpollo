import 'package:dartpollo_generator/generator/data/data.dart';
import 'package:dartpollo_generator/generator/data/enum_value_definition.dart';
import 'package:test/test.dart';

import '../../helpers.dart';

void main() {
  group('On enums', () {
    test(
      'Enums that are not used on result or input will be filtered out',
      () => testGenerator(
        query: query,
        schema: r'''
          schema {
            query: QueryRoot
          }

          type QueryRoot {
            q(e: input_enum!, i: Input!): QueryResponse
          }

          input Input {
            e: _InputInputEnum
          }

          type QueryResponse {
            e: MyEnum
          }

          enum MyEnum {
            A
            B
          }

          enum input_enum {
            C
            D
          }

          enum _InputInputEnum {
            _E
            _F
            _new
            new
          }

          type UnusedObject {
            e: UnusedEnum
          }

          input UnusedInput {
            u: UnusedEnum
          }

          enum UnusedEnum {
            G
            H
          }
        ''',
        libraryDefinition: libraryDefinition,
        generatedFile: generatedFile,
      ),
    );
  });
}

const query = r'''
  query custom($e: input_enum!, $i: Input!) {
    q(e: $e, i: $i) {
      e
    }
  }
''';

final LibraryDefinition libraryDefinition = LibraryDefinition(
  basename: r'**.graphql',
  queries: [
    QueryDefinition(
      name: QueryName(name: r'Custom$_QueryRoot'),
      operationName: r'custom',
      classes: [
        EnumDefinition(
          name: EnumName(name: r'MyEnum'),
          values: [
            EnumValueDefinition(name: EnumValueName(name: r'A')),
            EnumValueDefinition(name: EnumValueName(name: r'B')),
            EnumValueDefinition(name: EnumValueName(name: r'UNKNOWN')),
          ],
        ),
        EnumDefinition(
          name: EnumName(name: r'input_enum'),
          values: [
            EnumValueDefinition(name: EnumValueName(name: r'C')),
            EnumValueDefinition(name: EnumValueName(name: r'D')),
            EnumValueDefinition(name: EnumValueName(name: r'UNKNOWN')),
          ],
        ),
        EnumDefinition(
          name: EnumName(name: r'_InputInputEnum'),
          values: [
            EnumValueDefinition(name: EnumValueName(name: r'_E')),
            EnumValueDefinition(name: EnumValueName(name: r'_F')),
            EnumValueDefinition(name: EnumValueName(name: r'_new')),
            EnumValueDefinition(name: EnumValueName(name: r'new')),
            EnumValueDefinition(name: EnumValueName(name: r'UNKNOWN')),
          ],
        ),
        ClassDefinition(
          name: ClassName(name: r'Custom$_QueryRoot$_QueryResponse'),
          properties: [
            ClassProperty(
              type: TypeName(name: r'MyEnum'),
              name: const ClassPropertyName(name: r'e'),
              annotations: const [r'JsonKey(unknownEnumValue: MyEnum.unknown)'],
            ),
          ],
          typeNameField: const ClassPropertyName(name: r'__typename'),
        ),
        ClassDefinition(
          name: ClassName(name: r'Custom$_QueryRoot'),
          properties: [
            ClassProperty(
              type: TypeName(name: r'Custom$_QueryRoot$_QueryResponse'),
              name: const ClassPropertyName(name: r'q'),
            ),
          ],
          typeNameField: const ClassPropertyName(name: r'__typename'),
        ),
        ClassDefinition(
          name: ClassName(name: r'Input'),
          properties: [
            ClassProperty(
              type: TypeName(name: r'_InputInputEnum'),
              name: const ClassPropertyName(name: r'e'),
              annotations: const [
                r'JsonKey(unknownEnumValue: $InputInputEnum.unknown)',
              ],
            ),
          ],
          typeNameField: const ClassPropertyName(name: r'__typename'),
          isInput: true,
        ),
      ],
      inputs: [
        QueryInput(
          type: TypeName(name: r'input_enum', isNonNull: true),
          name: const QueryInputName(name: r'e'),
          annotations: const [r'JsonKey(unknownEnumValue: InputEnum.unknown)'],
        ),
        QueryInput(
          type: TypeName(name: r'Input', isNonNull: true),
          name: const QueryInputName(name: r'i'),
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
import 'package:equatable/equatable.dart';import 'package:gql/ast.dart';import 'package:json_annotation/json_annotation.dart';part '**.graphql.g.dart';@JsonSerializable(explicitToJson: true) class Custom$QueryRoot$QueryResponse extends JsonSerializable with EquatableMixin {Custom$QueryRoot$QueryResponse();

factory Custom$QueryRoot$QueryResponse.fromJson(Map<String, dynamic> json) => _$Custom$QueryRoot$QueryResponseFromJson(json);

@JsonKey(unknownEnumValue: MyEnum.unknown) MyEnum? e;

@override List<Object?> get props => [e];

@override Map<String, dynamic> toJson() => _$Custom$QueryRoot$QueryResponseToJson(this);

}
@JsonSerializable(explicitToJson: true) class Custom$QueryRoot extends JsonSerializable with EquatableMixin {Custom$QueryRoot();

factory Custom$QueryRoot.fromJson(Map<String, dynamic> json) => _$Custom$QueryRootFromJson(json);

Custom$QueryRoot$QueryResponse? q;

@override List<Object?> get props => [q];

@override Map<String, dynamic> toJson() => _$Custom$QueryRootToJson(this);

}
@JsonSerializable(explicitToJson: true) class Input extends JsonSerializable with EquatableMixin {Input({this.e});

factory Input.fromJson(Map<String, dynamic> json) => _$InputFromJson(json);

@JsonKey(unknownEnumValue: $InputInputEnum.unknown) $InputInputEnum? e;

@override List<Object?> get props => [e];

@override Map<String, dynamic> toJson() => _$InputToJson(this);

}
enum MyEnum {
  @JsonValue('A')a, @JsonValue('B')b, @JsonValue('UNKNOWN')unknown, 
}enum InputEnum {
  @JsonValue('C')c, @JsonValue('D')d, @JsonValue('UNKNOWN')unknown, 
}enum $InputInputEnum {
  @JsonValue('_E')$e, @JsonValue('_F')$f, @JsonValue('_new')$new, @JsonValue('new')kw$new, @JsonValue('UNKNOWN')unknown, 
}''';
