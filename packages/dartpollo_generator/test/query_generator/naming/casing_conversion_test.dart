import 'package:test/test.dart';

import '../../helpers.dart';

void main() {
  group('On types/fields names', () {
    test(
      'Casing will be converted accordingly (and JsonKey names willb e populated accordingly)',
      () => testGenerator(
        query: r'''
          query some_query($filter: Input!) {
            query(filter: $filter) {
              camelCaseField { s }
              PascalCaseField { s }
              snake_case_field { s }
              SCREAMING_SNAKE_CASE_FIELD { s }
              e
            }
            
          }''',
        schema: r'''
          type Query {
            query(input: Input): SomeObject
          }

          input Input {
            camelCaseField: camelCaseTypeInput
            PascalCaseField: PascalCaseTypeInput
            snake_case_field: snake_case_type_input
            SCREAMING_SNAKE_CASE_FIELD: SCREAMING_SNAKE_CASE_TYPE_INPUT
            e: MyEnum
          }

          type SomeObject {
            camelCaseField: camelCaseType
            PascalCaseField: PascalCaseType
            snake_case_field: snake_case_type
            SCREAMING_SNAKE_CASE_FIELD: SCREAMING_SNAKE_CASE_TYPE
            e: MyEnum
          }

          type camelCaseType {
            s: String
          }

          type PascalCaseType {
            s: String
          }

          type snake_case_type {
            s: String
          }

          type SCREAMING_SNAKE_CASE_TYPE {
            s: String
          }

          input camelCaseTypeInput {
            s: String
          }

          input PascalCaseTypeInput {
            s: String
          }

          input snake_case_type_input {
            s: String
          }

          input SCREAMING_SNAKE_CASE_TYPE_INPUT {
            s: String
          }

          enum MyEnum {
            camelCase
            PascalCase
            snake_case
            SCREAMING_SNAKE_CASE
          }
        ''',
        generatedFile: generatedFile,
        generateHelpers: true,
        namingScheme: 'simple',
      ),
    );
  });
}

const generatedFile = r'''// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

// dart format off
import 'package:dartpollo/dartpollo.dart';import 'package:equatable/equatable.dart';import 'package:gql/ast.dart';import 'package:json_annotation/json_annotation.dart';part '**.graphql.g.dart';@JsonSerializable(explicitToJson: true) class CamelCaseType extends JsonSerializable with EquatableMixin {CamelCaseType();

factory CamelCaseType.fromJson(Map<String, dynamic> json) => _$CamelCaseTypeFromJson(json);

String? s;

@override List<Object?> get props => [s];

@override Map<String, dynamic> toJson() => _$CamelCaseTypeToJson(this);

}
@JsonSerializable(explicitToJson: true) class PascalCaseType extends JsonSerializable with EquatableMixin {PascalCaseType();

factory PascalCaseType.fromJson(Map<String, dynamic> json) => _$PascalCaseTypeFromJson(json);

String? s;

@override List<Object?> get props => [s];

@override Map<String, dynamic> toJson() => _$PascalCaseTypeToJson(this);

}
@JsonSerializable(explicitToJson: true) class SnakeCaseType extends JsonSerializable with EquatableMixin {SnakeCaseType();

factory SnakeCaseType.fromJson(Map<String, dynamic> json) => _$SnakeCaseTypeFromJson(json);

String? s;

@override List<Object?> get props => [s];

@override Map<String, dynamic> toJson() => _$SnakeCaseTypeToJson(this);

}
@JsonSerializable(explicitToJson: true) class ScreamingSnakeCaseType extends JsonSerializable with EquatableMixin {ScreamingSnakeCaseType();

factory ScreamingSnakeCaseType.fromJson(Map<String, dynamic> json) => _$ScreamingSnakeCaseTypeFromJson(json);

String? s;

@override List<Object?> get props => [s];

@override Map<String, dynamic> toJson() => _$ScreamingSnakeCaseTypeToJson(this);

}
@JsonSerializable(explicitToJson: true) class SomeObject extends JsonSerializable with EquatableMixin {SomeObject();

factory SomeObject.fromJson(Map<String, dynamic> json) => _$SomeObjectFromJson(json);

CamelCaseType? camelCaseField;

@JsonKey(name: 'PascalCaseField') PascalCaseType? pascalCaseField;

@JsonKey(name: 'snake_case_field') SnakeCaseType? snakeCaseField;

@JsonKey(name: 'SCREAMING_SNAKE_CASE_FIELD') ScreamingSnakeCaseType? screamingSnakeCaseField;

@JsonKey(unknownEnumValue: MyEnum.unknown) MyEnum? e;

@override List<Object?> get props => [camelCaseField, pascalCaseField, snakeCaseField, screamingSnakeCaseField, e];

@override Map<String, dynamic> toJson() => _$SomeObjectToJson(this);

}
@JsonSerializable(explicitToJson: true) class SomeQuery$Query extends JsonSerializable with EquatableMixin {SomeQuery$Query();

factory SomeQuery$Query.fromJson(Map<String, dynamic> json) => _$SomeQuery$QueryFromJson(json);

SomeObject? query;

@override List<Object?> get props => [query];

@override Map<String, dynamic> toJson() => _$SomeQuery$QueryToJson(this);

}
@JsonSerializable(explicitToJson: true) class Input extends JsonSerializable with EquatableMixin {Input({this.camelCaseField, this.pascalCaseField, this.snakeCaseField, this.screamingSnakeCaseField, this.e, });

factory Input.fromJson(Map<String, dynamic> json) => _$InputFromJson(json);

CamelCaseTypeInput? camelCaseField;

@JsonKey(name: 'PascalCaseField') PascalCaseTypeInput? pascalCaseField;

@JsonKey(name: 'snake_case_field') SnakeCaseTypeInput? snakeCaseField;

@JsonKey(name: 'SCREAMING_SNAKE_CASE_FIELD') ScreamingSnakeCaseTypeInput? screamingSnakeCaseField;

@JsonKey(unknownEnumValue: MyEnum.unknown) MyEnum? e;

@override List<Object?> get props => [camelCaseField, pascalCaseField, snakeCaseField, screamingSnakeCaseField, e];

@override Map<String, dynamic> toJson() => _$InputToJson(this);

}
@JsonSerializable(explicitToJson: true) class CamelCaseTypeInput extends JsonSerializable with EquatableMixin {CamelCaseTypeInput({this.s});

factory CamelCaseTypeInput.fromJson(Map<String, dynamic> json) => _$CamelCaseTypeInputFromJson(json);

String? s;

@override List<Object?> get props => [s];

@override Map<String, dynamic> toJson() => _$CamelCaseTypeInputToJson(this);

}
@JsonSerializable(explicitToJson: true) class PascalCaseTypeInput extends JsonSerializable with EquatableMixin {PascalCaseTypeInput({this.s});

factory PascalCaseTypeInput.fromJson(Map<String, dynamic> json) => _$PascalCaseTypeInputFromJson(json);

String? s;

@override List<Object?> get props => [s];

@override Map<String, dynamic> toJson() => _$PascalCaseTypeInputToJson(this);

}
@JsonSerializable(explicitToJson: true) class SnakeCaseTypeInput extends JsonSerializable with EquatableMixin {SnakeCaseTypeInput({this.s});

factory SnakeCaseTypeInput.fromJson(Map<String, dynamic> json) => _$SnakeCaseTypeInputFromJson(json);

String? s;

@override List<Object?> get props => [s];

@override Map<String, dynamic> toJson() => _$SnakeCaseTypeInputToJson(this);

}
@JsonSerializable(explicitToJson: true) class ScreamingSnakeCaseTypeInput extends JsonSerializable with EquatableMixin {ScreamingSnakeCaseTypeInput({this.s});

factory ScreamingSnakeCaseTypeInput.fromJson(Map<String, dynamic> json) => _$ScreamingSnakeCaseTypeInputFromJson(json);

String? s;

@override List<Object?> get props => [s];

@override Map<String, dynamic> toJson() => _$ScreamingSnakeCaseTypeInputToJson(this);

}
enum MyEnum {
  @JsonValue('camelCase')camelCase, @JsonValue('PascalCase')pascalCase, @JsonValue('snake_case')snakeCase, @JsonValue('SCREAMING_SNAKE_CASE')screamingSnakeCase, @JsonValue('UNKNOWN')unknown, 
}@JsonSerializable(explicitToJson: true) class SomeQueryArguments extends JsonSerializable with EquatableMixin {SomeQueryArguments({required this.filter});

@override factory SomeQueryArguments.fromJson(Map<String, dynamic> json) => _$SomeQueryArgumentsFromJson(json);

late Input filter;

@override List<Object?> get props => [filter];

@override Map<String, dynamic> toJson() => _$SomeQueryArgumentsToJson(this);

}
final SOME_QUERY_QUERY_DOCUMENT_OPERATION_NAME = 'some_query';
final SOME_QUERY_QUERY_DOCUMENT = 
DocumentNode(definitions: [OperationDefinitionNode(type: OperationType.query, name: NameNode(value: 'some_query'), variableDefinitions: [VariableDefinitionNode(variable: VariableNode(name: NameNode(value: 'filter')), type: NamedTypeNode(name: NameNode(value: 'Input'), isNonNull: true, ), defaultValue: DefaultValueNode(value: null), directives: [], )], directives: [], selectionSet: SelectionSetNode(selections: [FieldNode(name: NameNode(value: 'query'), alias: null, arguments: [ArgumentNode(name: NameNode(value: 'filter'), value: VariableNode(name: NameNode(value: 'filter')), )], directives: [], selectionSet: SelectionSetNode(selections: [FieldNode(name: NameNode(value: 'camelCaseField'), alias: null, arguments: [], directives: [], selectionSet: SelectionSetNode(selections: [FieldNode(name: NameNode(value: 's'), alias: null, arguments: [], directives: [], selectionSet: null, )]), ), FieldNode(name: NameNode(value: 'PascalCaseField'), alias: null, arguments: [], directives: [], selectionSet: SelectionSetNode(selections: [FieldNode(name: NameNode(value: 's'), alias: null, arguments: [], directives: [], selectionSet: null, )]), ), FieldNode(name: NameNode(value: 'snake_case_field'), alias: null, arguments: [], directives: [], selectionSet: SelectionSetNode(selections: [FieldNode(name: NameNode(value: 's'), alias: null, arguments: [], directives: [], selectionSet: null, )]), ), FieldNode(name: NameNode(value: 'SCREAMING_SNAKE_CASE_FIELD'), alias: null, arguments: [], directives: [], selectionSet: SelectionSetNode(selections: [FieldNode(name: NameNode(value: 's'), alias: null, arguments: [], directives: [], selectionSet: null, )]), ), FieldNode(name: NameNode(value: 'e'), alias: null, arguments: [], directives: [], selectionSet: null, ), ]), )]), )])
;class SomeQueryQuery extends GraphQLQuery<SomeQuery$Query, SomeQueryArguments> {SomeQueryQuery({required this.variables});

@override final DocumentNode document = SOME_QUERY_QUERY_DOCUMENT;

@override final String operationName = SOME_QUERY_QUERY_DOCUMENT_OPERATION_NAME;

@override final SomeQueryArguments variables;

@override List<Object?> get props => [document, operationName, variables];

@override SomeQuery$Query parse(Map<String, dynamic> json) => SomeQuery$Query.fromJson(json);

}
''';
