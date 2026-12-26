import 'package:test/test.dart';

import '../helpers.dart';

void main() {
  group('On query generation', () {
    test(
      'The selection from query can nest',
      () => testGenerator(
        query: r'''
            query some_query {
          s
          o {
            st
            ob {
              str
            }
          }
        }
            ''',
        schema: r'''
            schema {
              query: Result
            }

            type Result {
              s: String
              o: SomeObject
            }

            type SomeObject {
              st: String
              ob: [AnotherObject]
            }

            type AnotherObject {
              str: String
            }
      ''',
        generatedFile: r'''// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

// dart format off
import 'package:equatable/equatable.dart';import 'package:gql/ast.dart';import 'package:json_annotation/json_annotation.dart';part '**.graphql.g.dart';@JsonSerializable(explicitToJson: true) class SomeQuery$Result$SomeObject$AnotherObject extends JsonSerializable with EquatableMixin {SomeQuery$Result$SomeObject$AnotherObject();

factory SomeQuery$Result$SomeObject$AnotherObject.fromJson(Map<String, dynamic> json) => _$SomeQuery$Result$SomeObject$AnotherObjectFromJson(json);

String? str;

@override List<Object?> get props => [str];

@override Map<String, dynamic> toJson() => _$SomeQuery$Result$SomeObject$AnotherObjectToJson(this);

}
@JsonSerializable(explicitToJson: true) class SomeQuery$Result$SomeObject extends JsonSerializable with EquatableMixin {SomeQuery$Result$SomeObject();

factory SomeQuery$Result$SomeObject.fromJson(Map<String, dynamic> json) => _$SomeQuery$Result$SomeObjectFromJson(json);

String? st;

List<SomeQuery$Result$SomeObject$AnotherObject?>? ob;

@override List<Object?> get props => [st, ob];

@override Map<String, dynamic> toJson() => _$SomeQuery$Result$SomeObjectToJson(this);

}
@JsonSerializable(explicitToJson: true) class SomeQuery$Result extends JsonSerializable with EquatableMixin {SomeQuery$Result();

factory SomeQuery$Result.fromJson(Map<String, dynamic> json) => _$SomeQuery$ResultFromJson(json);

String? s;

SomeQuery$Result$SomeObject? o;

@override List<Object?> get props => [s, o];

@override Map<String, dynamic> toJson() => _$SomeQuery$ResultToJson(this);

}
''',
      ),
    );
  });
}
