import 'package:test/test.dart';

import '../../helpers.dart';

void main() {
  group('On AST schema', () {
    test(
      'When schema declaration is missing',
      () => testGenerator(
        query: query,
        schema: r'''
          type Query {
            a: String
          }
        ''',
        generatedFile: generatedFile,
      ),
    );
  });
}

const query = r'''
query {
  a
}
''';

const generatedFile = r'''// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

// dart format off
import 'package:equatable/equatable.dart';import 'package:gql/ast.dart';import 'package:json_annotation/json_annotation.dart';part '**.graphql.g.dart';@JsonSerializable(explicitToJson: true) class Query$Query extends JsonSerializable with EquatableMixin {Query$Query();

factory Query$Query.fromJson(Map<String, dynamic> json) => _$Query$QueryFromJson(json);

String? a;

@override List<Object?> get props => [a];

@override Map<String, dynamic> toJson() => _$Query$QueryToJson(this);

}
''';
