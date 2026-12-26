import 'package:test/test.dart';

import '../../helpers.dart';

void main() {
  group('On aliases', () {
    test(
      'Leaves can be aliased',
      () => testGenerator(
        query: query,
        schema: r'''
          schema {
            query: Response
          }

          type Response {
            s: String
            o: SomeObject
            ob: [SomeObject]
          }

          type SomeObject {
            e: MyEnum
          }
          
          enum MyEnum {
            A
            B
          }
        ''',
        generatedFile: generatedFile,
      ),
    );
  });
}

const query = r'''
        query some_query {
          thisIsAString: s
          o {
            thisIsAnEnum: e
          }
        }
        ''';

const generatedFile = r'''// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

// dart format off
import 'package:equatable/equatable.dart';import 'package:gql/ast.dart';import 'package:json_annotation/json_annotation.dart';part '**.graphql.g.dart';@JsonSerializable(explicitToJson: true) class SomeQuery$Response$SomeObject extends JsonSerializable with EquatableMixin {SomeQuery$Response$SomeObject();

factory SomeQuery$Response$SomeObject.fromJson(Map<String, dynamic> json) => _$SomeQuery$Response$SomeObjectFromJson(json);

@JsonKey(unknownEnumValue: MyEnum.unknown) MyEnum? thisIsAnEnum;

@override List<Object?> get props => [thisIsAnEnum];

@override Map<String, dynamic> toJson() => _$SomeQuery$Response$SomeObjectToJson(this);

}
@JsonSerializable(explicitToJson: true) class SomeQuery$Response extends JsonSerializable with EquatableMixin {SomeQuery$Response();

factory SomeQuery$Response.fromJson(Map<String, dynamic> json) => _$SomeQuery$ResponseFromJson(json);

String? thisIsAString;

SomeQuery$Response$SomeObject? o;

@override List<Object?> get props => [thisIsAString, o];

@override Map<String, dynamic> toJson() => _$SomeQuery$ResponseToJson(this);

}
enum MyEnum {
  @JsonValue('A')a, @JsonValue('B')b, @JsonValue('UNKNOWN')unknown, 
}''';
