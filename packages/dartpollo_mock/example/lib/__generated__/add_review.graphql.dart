// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark
// ignore_for_file: must_be_immutable

// dart format off
import 'package:dartpollo/dartpollo.dart';import 'package:equatable/equatable.dart';import 'package:gql/ast.dart';import 'package:json_annotation/json_annotation.dart';part 'add_review.graphql.g.dart';@JsonSerializable(explicitToJson: true) class AddReview$Mutation$Review extends JsonSerializable with EquatableMixin {AddReview$Mutation$Review();

factory AddReview$Mutation$Review.fromJson(Map<String, dynamic> json) => _$AddReview$Mutation$ReviewFromJson(json);

late String id;

late int rating;

@override List<Object?> get props => [id, rating];

@override Map<String, dynamic> toJson() => _$AddReview$Mutation$ReviewToJson(this);

}
@JsonSerializable(explicitToJson: true) class AddReview$Mutation extends JsonSerializable with EquatableMixin {AddReview$Mutation();

factory AddReview$Mutation.fromJson(Map<String, dynamic> json) => _$AddReview$MutationFromJson(json);

late AddReview$Mutation$Review addReview;

@override List<Object?> get props => [addReview];

@override Map<String, dynamic> toJson() => _$AddReview$MutationToJson(this);

}
@JsonSerializable(explicitToJson: true) class AddReviewInput extends JsonSerializable with EquatableMixin {AddReviewInput({required this.productId, required this.author, required this.rating, this.text, });

factory AddReviewInput.fromJson(Map<String, dynamic> json) => _$AddReviewInputFromJson(json);

late String productId;

late String author;

late int rating;

String? text;

@override List<Object?> get props => [productId, author, rating, text];

@override Map<String, dynamic> toJson() => _$AddReviewInputToJson(this);

}
@JsonSerializable(explicitToJson: true) class AddReviewArguments extends JsonSerializable with EquatableMixin {AddReviewArguments({required this.input});

@override factory AddReviewArguments.fromJson(Map<String, dynamic> json) => _$AddReviewArgumentsFromJson(json);

late AddReviewInput input;

@override List<Object?> get props => [input];

@override Map<String, dynamic> toJson() => _$AddReviewArgumentsToJson(this);

}
final ADD_REVIEW_MUTATION_DOCUMENT_OPERATION_NAME = 'AddReview';
final ADD_REVIEW_MUTATION_DOCUMENT = 
DocumentNode(definitions: [OperationDefinitionNode(type: OperationType.mutation, name: NameNode(value: 'AddReview'), variableDefinitions: [VariableDefinitionNode(variable: VariableNode(name: NameNode(value: 'input')), type: NamedTypeNode(name: NameNode(value: 'AddReviewInput'), isNonNull: true, ), defaultValue: DefaultValueNode(value: null), directives: [], )], directives: [], selectionSet: SelectionSetNode(selections: [FieldNode(name: NameNode(value: 'addReview'), alias: null, arguments: [ArgumentNode(name: NameNode(value: 'input'), value: VariableNode(name: NameNode(value: 'input')), )], directives: [], selectionSet: SelectionSetNode(selections: [FieldNode(name: NameNode(value: 'id'), alias: null, arguments: [], directives: [], selectionSet: null, ), FieldNode(name: NameNode(value: 'rating'), alias: null, arguments: [], directives: [], selectionSet: null, ), ]), )]), )])
;class AddReviewMutation extends GraphQLQuery<AddReview$Mutation, AddReviewArguments> {AddReviewMutation({required this.variables});

@override final DocumentNode document = ADD_REVIEW_MUTATION_DOCUMENT;

@override final String operationName = ADD_REVIEW_MUTATION_DOCUMENT_OPERATION_NAME;

@override final AddReviewArguments variables;

@override List<Object?> get props => [document, operationName, variables];

@override AddReview$Mutation parse(Map<String, dynamic> json) => AddReview$Mutation.fromJson(json);

}
