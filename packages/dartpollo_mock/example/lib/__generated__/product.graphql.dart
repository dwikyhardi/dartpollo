// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark
// ignore_for_file: must_be_immutable

// dart format off
import 'package:dartpollo/dartpollo.dart';import 'package:equatable/equatable.dart';import 'package:gql/ast.dart';import 'package:json_annotation/json_annotation.dart';part 'product.graphql.g.dart';@JsonSerializable(explicitToJson: true) class Product$Query$Product$ReviewConnection$Review extends JsonSerializable with EquatableMixin {Product$Query$Product$ReviewConnection$Review();

factory Product$Query$Product$ReviewConnection$Review.fromJson(Map<String, dynamic> json) => _$Product$Query$Product$ReviewConnection$ReviewFromJson(json);

late String author;

late int rating;

String? text;

@override List<Object?> get props => [author, rating, text];

@override Map<String, dynamic> toJson() => _$Product$Query$Product$ReviewConnection$ReviewToJson(this);

}
@JsonSerializable(explicitToJson: true) class Product$Query$Product$ReviewConnection extends JsonSerializable with EquatableMixin {Product$Query$Product$ReviewConnection();

factory Product$Query$Product$ReviewConnection.fromJson(Map<String, dynamic> json) => _$Product$Query$Product$ReviewConnectionFromJson(json);

late int totalCount;

late List<Product$Query$Product$ReviewConnection$Review> nodes;

@override List<Object?> get props => [totalCount, nodes];

@override Map<String, dynamic> toJson() => _$Product$Query$Product$ReviewConnectionToJson(this);

}
@JsonSerializable(explicitToJson: true) class Product$Query$Product extends JsonSerializable with EquatableMixin {Product$Query$Product();

factory Product$Query$Product.fromJson(Map<String, dynamic> json) => _$Product$Query$ProductFromJson(json);

late String name;

late Product$Query$Product$ReviewConnection reviews;

@override List<Object?> get props => [name, reviews];

@override Map<String, dynamic> toJson() => _$Product$Query$ProductToJson(this);

}
@JsonSerializable(explicitToJson: true) class Product$Query extends JsonSerializable with EquatableMixin {Product$Query();

factory Product$Query.fromJson(Map<String, dynamic> json) => _$Product$QueryFromJson(json);

Product$Query$Product? product;

@override List<Object?> get props => [product];

@override Map<String, dynamic> toJson() => _$Product$QueryToJson(this);

}
@JsonSerializable(explicitToJson: true) class ProductArguments extends JsonSerializable with EquatableMixin {ProductArguments({required this.id});

@override factory ProductArguments.fromJson(Map<String, dynamic> json) => _$ProductArgumentsFromJson(json);

late String id;

@override List<Object?> get props => [id];

@override Map<String, dynamic> toJson() => _$ProductArgumentsToJson(this);

}
final PRODUCT_QUERY_DOCUMENT_OPERATION_NAME = 'Product';
final PRODUCT_QUERY_DOCUMENT = 
DocumentNode(definitions: [OperationDefinitionNode(type: OperationType.query, name: NameNode(value: 'Product'), variableDefinitions: [VariableDefinitionNode(variable: VariableNode(name: NameNode(value: 'id')), type: NamedTypeNode(name: NameNode(value: 'ID'), isNonNull: true, ), defaultValue: DefaultValueNode(value: null), directives: [], )], directives: [], selectionSet: SelectionSetNode(selections: [FieldNode(name: NameNode(value: 'product'), alias: null, arguments: [ArgumentNode(name: NameNode(value: 'id'), value: VariableNode(name: NameNode(value: 'id')), )], directives: [], selectionSet: SelectionSetNode(selections: [FieldNode(name: NameNode(value: 'name'), alias: null, arguments: [], directives: [], selectionSet: null, ), FieldNode(name: NameNode(value: 'reviews'), alias: null, arguments: [ArgumentNode(name: NameNode(value: 'first'), value: IntValueNode(value: '3'), )], directives: [], selectionSet: SelectionSetNode(selections: [FieldNode(name: NameNode(value: 'totalCount'), alias: null, arguments: [], directives: [], selectionSet: null, ), FieldNode(name: NameNode(value: 'nodes'), alias: null, arguments: [], directives: [], selectionSet: SelectionSetNode(selections: [FieldNode(name: NameNode(value: 'author'), alias: null, arguments: [], directives: [], selectionSet: null, ), FieldNode(name: NameNode(value: 'rating'), alias: null, arguments: [], directives: [], selectionSet: null, ), FieldNode(name: NameNode(value: 'text'), alias: null, arguments: [], directives: [], selectionSet: null, ), ]), ), ]), ), ]), )]), )])
;class ProductQuery extends GraphQLQuery<Product$Query, ProductArguments> {ProductQuery({required this.variables});

@override final DocumentNode document = PRODUCT_QUERY_DOCUMENT;

@override final String operationName = PRODUCT_QUERY_DOCUMENT_OPERATION_NAME;

@override final ProductArguments variables;

@override List<Object?> get props => [document, operationName, variables];

@override Product$Query parse(Map<String, dynamic> json) => Product$Query.fromJson(json);

}
