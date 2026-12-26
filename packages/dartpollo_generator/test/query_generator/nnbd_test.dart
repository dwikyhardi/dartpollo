import 'package:test/test.dart';

import '../helpers.dart';

void main() {
  test(
    'On lists and nullability',
    () => testGenerator(
      query: 'query { i, inn, li, linn, lnni, lnninn, matrix, matrixnn }',
      schema: r'''
        type Query {
          i: Int
          inn: Int!
          li: [Int]
          linn: [Int!]
          lnni: [Int]!
          lnninn: [Int!]!
          matrix: [[Int]]
          matrixnn: [[Int!]!]!
        }
      ''',
      generatedFile: listsOutput,
    ),
  );
}

const listsOutput = r'''// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

// dart format off
import 'package:equatable/equatable.dart';import 'package:gql/ast.dart';import 'package:json_annotation/json_annotation.dart';part '**.graphql.g.dart';@JsonSerializable(explicitToJson: true) class Query$Query extends JsonSerializable with EquatableMixin {Query$Query();

factory Query$Query.fromJson(Map<String, dynamic> json) => _$Query$QueryFromJson(json);

int? i;

late int inn;

List<int?>? li;

List<int>? linn;

late List<int?> lnni;

late List<int> lnninn;

List<List<int?>?>? matrix;

late List<List<int>> matrixnn;

@override List<Object?> get props => [i, inn, li, linn, lnni, lnninn, matrix, matrixnn];

@override Map<String, dynamic> toJson() => _$Query$QueryToJson(this);

}
''';
