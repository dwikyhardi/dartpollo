import 'package:test/test.dart';

import '../../helpers.dart';

void main() {
  group('On input objects', () {
    test(
      'Custom scalars should be coerced',
      () => testGenerator(
        query: query,
        schema: r'''
          scalar MyUuid

          schema {
            mutation: MutationRoot
          }

          type MutationRoot {
            mut(input: Input!, previousId: MyUuid, listIds: [MyUuid]): MutationResponse
          } 

          type MutationResponse {
            s: String
          }

          input Input {
            id: MyUuid!
            idNullabe: MyUuid
          }
          ''',
        generatedFile: generatedFile,
        generateHelpers: true,
        builderOptionsMap: {
          'scalar_mapping': [
            {
              'graphql_type': 'MyUuid',
              'custom_parser_import': 'package:example/src/custom_parser.dart',
              'dart_type': {
                'name': 'MyUuid',
                'imports': ['package:uuid/uuid.dart'],
              },
            },
          ],
        },
      ),
    );
  });
}

const query = r'''
mutation custom($input: Input!, $previousId: MyUuid, $listIds: [MyUuid]) {
  mut(input: $input, previousId: $previousId, listIds: $listIds) {
    s
  }
}
''';

const generatedFile = r'''// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

// dart format off
import 'package:dartpollo/dartpollo.dart';import 'package:equatable/equatable.dart';import 'package:example/src/custom_parser.dart';import 'package:gql/ast.dart';import 'package:json_annotation/json_annotation.dart';import 'package:uuid/uuid.dart';part '**.graphql.g.dart';@JsonSerializable(explicitToJson: true) class Custom$MutationRoot$MutationResponse extends JsonSerializable with EquatableMixin {Custom$MutationRoot$MutationResponse();

factory Custom$MutationRoot$MutationResponse.fromJson(Map<String, dynamic> json) => _$Custom$MutationRoot$MutationResponseFromJson(json);

String? s;

@override List<Object?> get props => [s];

@override Map<String, dynamic> toJson() => _$Custom$MutationRoot$MutationResponseToJson(this);

}
@JsonSerializable(explicitToJson: true) class Custom$MutationRoot extends JsonSerializable with EquatableMixin {Custom$MutationRoot();

factory Custom$MutationRoot.fromJson(Map<String, dynamic> json) => _$Custom$MutationRootFromJson(json);

Custom$MutationRoot$MutationResponse? mut;

@override List<Object?> get props => [mut];

@override Map<String, dynamic> toJson() => _$Custom$MutationRootToJson(this);

}
@JsonSerializable(explicitToJson: true) class Input extends JsonSerializable with EquatableMixin {Input({required this.id, this.idNullabe, });

factory Input.fromJson(Map<String, dynamic> json) => _$InputFromJson(json);

@JsonKey(fromJson: fromGraphQLMyUuidToDartMyUuid, toJson: fromDartMyUuidToGraphQLMyUuid) late MyUuid id;

@JsonKey(fromJson: fromGraphQLMyUuidNullableToDartMyUuidNullable, toJson: fromDartMyUuidNullableToGraphQLMyUuidNullable) MyUuid? idNullabe;

@override List<Object?> get props => [id, idNullabe];

@override Map<String, dynamic> toJson() => _$InputToJson(this);

}
@JsonSerializable(explicitToJson: true) class CustomArguments extends JsonSerializable with EquatableMixin {CustomArguments({required this.input, this.previousId, this.listIds, });

@override factory CustomArguments.fromJson(Map<String, dynamic> json) => _$CustomArgumentsFromJson(json);

late Input input;

@JsonKey(fromJson: fromGraphQLMyUuidNullableToDartMyUuidNullable, toJson: fromDartMyUuidNullableToGraphQLMyUuidNullable) final MyUuid? previousId;

@JsonKey(fromJson: fromGraphQLListNullableMyUuidNullableToDartListNullableMyUuidNullable, toJson: fromDartListNullableMyUuidNullableToGraphQLListNullableMyUuidNullable) final List<MyUuid?>? listIds;

@override List<Object?> get props => [input, previousId, listIds];

@override Map<String, dynamic> toJson() => _$CustomArgumentsToJson(this);

}
final CUSTOM_MUTATION_DOCUMENT_OPERATION_NAME = 'custom';
final CUSTOM_MUTATION_DOCUMENT = 
DocumentNode(definitions: [OperationDefinitionNode(type: OperationType.mutation, name: NameNode(value: 'custom'), variableDefinitions: [VariableDefinitionNode(variable: VariableNode(name: NameNode(value: 'input')), type: NamedTypeNode(name: NameNode(value: 'Input'), isNonNull: true, ), defaultValue: DefaultValueNode(value: null), directives: [], ), VariableDefinitionNode(variable: VariableNode(name: NameNode(value: 'previousId')), type: NamedTypeNode(name: NameNode(value: 'MyUuid'), isNonNull: false, ), defaultValue: DefaultValueNode(value: null), directives: [], ), VariableDefinitionNode(variable: VariableNode(name: NameNode(value: 'listIds')), type: ListTypeNode(type: NamedTypeNode(name: NameNode(value: 'MyUuid'), isNonNull: false, ), isNonNull: false, ), defaultValue: DefaultValueNode(value: null), directives: [], ), ], directives: [], selectionSet: SelectionSetNode(selections: [FieldNode(name: NameNode(value: 'mut'), alias: null, arguments: [ArgumentNode(name: NameNode(value: 'input'), value: VariableNode(name: NameNode(value: 'input')), ), ArgumentNode(name: NameNode(value: 'previousId'), value: VariableNode(name: NameNode(value: 'previousId')), ), ArgumentNode(name: NameNode(value: 'listIds'), value: VariableNode(name: NameNode(value: 'listIds')), ), ], directives: [], selectionSet: SelectionSetNode(selections: [FieldNode(name: NameNode(value: 's'), alias: null, arguments: [], directives: [], selectionSet: null, )]), )]), )])
;class CustomMutation extends GraphQLQuery<Custom$MutationRoot, CustomArguments> {CustomMutation({required this.variables});

@override final DocumentNode document = CUSTOM_MUTATION_DOCUMENT;

@override final String operationName = CUSTOM_MUTATION_DOCUMENT_OPERATION_NAME;

@override final CustomArguments variables;

@override List<Object?> get props => [document, operationName, variables];

@override Custom$MutationRoot parse(Map<String, dynamic> json) => Custom$MutationRoot.fromJson(json);

}
''';
