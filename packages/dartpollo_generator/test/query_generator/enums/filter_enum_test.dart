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
