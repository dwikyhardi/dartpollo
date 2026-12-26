import 'package:dartpollo_generator/generator/data/data.dart';
import 'package:test/test.dart';

import '../../helpers.dart';

void main() {
  group('Recursive input objects', () {
    test(
      r'''Dartpollo won't StackOverflow on recursive input objects''',
      () => testGenerator(
        query: query,
        schema: r'''
          type Mutation {
            mut(input: Input!): String
          }

          input Input {
            and: Input
            or: Input
          }
        ''',
        libraryDefinition: libraryDefinition,
        generatedFile: generatedFile,
      ),
    );
  });
}

const query = r'''
mutation custom($input: Input!) {
  mut(input: $input)
}
''';

final LibraryDefinition libraryDefinition = LibraryDefinition(
  basename: r'**.graphql',
  queries: [
    QueryDefinition(
      name: QueryName(name: r'Custom$_Mutation'),
      operationName: r'custom',
      classes: [
        ClassDefinition(
          name: ClassName(name: r'Custom$_Mutation'),
          properties: [
            ClassProperty(
              type: DartTypeName(name: r'String'),
              name: const ClassPropertyName(name: r'mut'),
            ),
          ],
          typeNameField: const ClassPropertyName(name: r'__typename'),
        ),
        ClassDefinition(
          name: ClassName(name: r'Input'),
          properties: [
            ClassProperty(
              type: TypeName(name: r'Input'),
              name: const ClassPropertyName(name: r'and'),
            ),
            ClassProperty(
              type: TypeName(name: r'Input'),
              name: const ClassPropertyName(name: r'or'),
            ),
          ],
          typeNameField: const ClassPropertyName(name: r'__typename'),
          isInput: true,
        ),
      ],
      inputs: [
        QueryInput(
          type: TypeName(name: r'Input', isNonNull: true),
          name: const QueryInputName(name: r'input'),
        ),
      ],
      suffix: r'Mutation',
    ),
  ],
);

const generatedFile = r'''// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

// dart format off
import 'package:equatable/equatable.dart';import 'package:gql/ast.dart';import 'package:json_annotation/json_annotation.dart';part '**.graphql.g.dart';@JsonSerializable(explicitToJson: true) class Custom$Mutation extends JsonSerializable with EquatableMixin {Custom$Mutation();

factory Custom$Mutation.fromJson(Map<String, dynamic> json) => _$Custom$MutationFromJson(json);

String? mut;

@override List<Object?> get props => [mut];

@override Map<String, dynamic> toJson() => _$Custom$MutationToJson(this);

}
@JsonSerializable(explicitToJson: true) class Input extends JsonSerializable with EquatableMixin {Input({this.and, this.or, });

factory Input.fromJson(Map<String, dynamic> json) => _$InputFromJson(json);

Input? and;

Input? or;

@override List<Object?> get props => [and, or];

@override Map<String, dynamic> toJson() => _$InputToJson(this);

}
''';
