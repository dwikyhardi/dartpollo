import 'package:test/test.dart';

import '../../helpers.dart';

void main() {
  group('On enum list', () {
    test(
      'Enums as lists are generated correctly',
      () => testGenerator(
        query: query,
        generatedFile: generatedFile,
        schema: r'''
          schema {
            query: QueryRoot
          }
          
          type QueryRoot {
            q: QueryResponse
          }
          
          type QueryResponse {
            le: [MyEnum]
          }
          
          enum MyEnum {
            A
            B
          }''',
      ),
    );
  });
}

const query = r'''
query custom {
  q {
    le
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

@JsonKey(unknownEnumValue: MyEnum.unknown) List<MyEnum?>? le;

@override List<Object?> get props => [le];

@override Map<String, dynamic> toJson() => _$Custom$QueryRoot$QueryResponseToJson(this);

}
@JsonSerializable(explicitToJson: true) class Custom$QueryRoot extends JsonSerializable with EquatableMixin {Custom$QueryRoot();

factory Custom$QueryRoot.fromJson(Map<String, dynamic> json) => _$Custom$QueryRootFromJson(json);

Custom$QueryRoot$QueryResponse? q;

@override List<Object?> get props => [q];

@override Map<String, dynamic> toJson() => _$Custom$QueryRootToJson(this);

}
enum MyEnum {
  @JsonValue('A')a, @JsonValue('B')b, @JsonValue('UNKNOWN')unknown, 
}''';
