// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark
// ignore_for_file: must_be_immutable

// dart format off
import 'package:dartpollo/dartpollo.dart';import 'package:equatable/equatable.dart';import 'package:gql/ast.dart';import 'package:json_annotation/json_annotation.dart';part 'products.graphql.g.dart';@JsonSerializable(explicitToJson: true) class Products$Query$Product extends JsonSerializable with EquatableMixin {Products$Query$Product();

factory Products$Query$Product.fromJson(Map<String, dynamic> json) => _$Products$Query$ProductFromJson(json);

late String id;

late String name;

late double price;

@JsonKey(unknownEnumValue: Stock.unknown) late Stock stock;

@override List<Object?> get props => [id, name, price, stock];

@override Map<String, dynamic> toJson() => _$Products$Query$ProductToJson(this);

}
@JsonSerializable(explicitToJson: true) class Products$Query extends JsonSerializable with EquatableMixin {Products$Query();

factory Products$Query.fromJson(Map<String, dynamic> json) => _$Products$QueryFromJson(json);

late List<Products$Query$Product> products;

@override List<Object?> get props => [products];

@override Map<String, dynamic> toJson() => _$Products$QueryToJson(this);

}
enum Stock {
  @JsonValue('AVAILABLE')available, @JsonValue('LOW')low, @JsonValue('SOLD_OUT')soldOut, @JsonValue('UNKNOWN')unknown, 
}@JsonSerializable(explicitToJson: true) class ProductsArguments extends JsonSerializable with EquatableMixin {ProductsArguments({this.stock, this.limit, });

@override factory ProductsArguments.fromJson(Map<String, dynamic> json) => _$ProductsArgumentsFromJson(json);

@JsonKey(unknownEnumValue: Stock.unknown) final Stock? stock;

final int? limit;

@override List<Object?> get props => [stock, limit];

@override Map<String, dynamic> toJson() => _$ProductsArgumentsToJson(this);

}
final PRODUCTS_QUERY_DOCUMENT_OPERATION_NAME = 'Products';
final PRODUCTS_QUERY_DOCUMENT = 
DocumentNode(definitions: [OperationDefinitionNode(type: OperationType.query, name: NameNode(value: 'Products'), variableDefinitions: [VariableDefinitionNode(variable: VariableNode(name: NameNode(value: 'stock')), type: NamedTypeNode(name: NameNode(value: 'Stock'), isNonNull: false, ), defaultValue: DefaultValueNode(value: null), directives: [], ), VariableDefinitionNode(variable: VariableNode(name: NameNode(value: 'limit')), type: NamedTypeNode(name: NameNode(value: 'Int'), isNonNull: false, ), defaultValue: DefaultValueNode(value: null), directives: [], ), ], directives: [], selectionSet: SelectionSetNode(selections: [FieldNode(name: NameNode(value: 'products'), alias: null, arguments: [ArgumentNode(name: NameNode(value: 'stock'), value: VariableNode(name: NameNode(value: 'stock')), ), ArgumentNode(name: NameNode(value: 'limit'), value: VariableNode(name: NameNode(value: 'limit')), ), ], directives: [], selectionSet: SelectionSetNode(selections: [FieldNode(name: NameNode(value: 'id'), alias: null, arguments: [], directives: [], selectionSet: null, ), FieldNode(name: NameNode(value: 'name'), alias: null, arguments: [], directives: [], selectionSet: null, ), FieldNode(name: NameNode(value: 'price'), alias: null, arguments: [], directives: [], selectionSet: null, ), FieldNode(name: NameNode(value: 'stock'), alias: null, arguments: [], directives: [], selectionSet: null, ), ]), )]), )])
;class ProductsQuery extends GraphQLQuery<Products$Query, ProductsArguments> {ProductsQuery({required this.variables});

@override final DocumentNode document = PRODUCTS_QUERY_DOCUMENT;

@override final String operationName = PRODUCTS_QUERY_DOCUMENT_OPERATION_NAME;

@override final ProductsArguments variables;

@override List<Object?> get props => [document, operationName, variables];

@override Products$Query parse(Map<String, dynamic> json) => Products$Query.fromJson(json);

}
