// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'product.graphql.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Product$Query$Product$ReviewConnection$Review
_$Product$Query$Product$ReviewConnection$ReviewFromJson(
  Map<String, dynamic> json,
) => Product$Query$Product$ReviewConnection$Review()
  ..author = json['author'] as String
  ..rating = (json['rating'] as num).toInt()
  ..text = json['text'] as String?;

Map<String, dynamic> _$Product$Query$Product$ReviewConnection$ReviewToJson(
  Product$Query$Product$ReviewConnection$Review instance,
) => <String, dynamic>{
  'author': instance.author,
  'rating': instance.rating,
  'text': instance.text,
};

Product$Query$Product$ReviewConnection
_$Product$Query$Product$ReviewConnectionFromJson(Map<String, dynamic> json) =>
    Product$Query$Product$ReviewConnection()
      ..totalCount = (json['totalCount'] as num).toInt()
      ..nodes = (json['nodes'] as List<dynamic>)
          .map(
            (e) => Product$Query$Product$ReviewConnection$Review.fromJson(
              e as Map<String, dynamic>,
            ),
          )
          .toList();

Map<String, dynamic> _$Product$Query$Product$ReviewConnectionToJson(
  Product$Query$Product$ReviewConnection instance,
) => <String, dynamic>{
  'totalCount': instance.totalCount,
  'nodes': instance.nodes.map((e) => e.toJson()).toList(),
};

Product$Query$Product _$Product$Query$ProductFromJson(
  Map<String, dynamic> json,
) => Product$Query$Product()
  ..name = json['name'] as String
  ..reviews = Product$Query$Product$ReviewConnection.fromJson(
    json['reviews'] as Map<String, dynamic>,
  );

Map<String, dynamic> _$Product$Query$ProductToJson(
  Product$Query$Product instance,
) => <String, dynamic>{
  'name': instance.name,
  'reviews': instance.reviews.toJson(),
};

Product$Query _$Product$QueryFromJson(Map<String, dynamic> json) =>
    Product$Query()
      ..product = json['product'] == null
          ? null
          : Product$Query$Product.fromJson(
              json['product'] as Map<String, dynamic>,
            );

Map<String, dynamic> _$Product$QueryToJson(Product$Query instance) =>
    <String, dynamic>{'product': instance.product?.toJson()};

ProductArguments _$ProductArgumentsFromJson(Map<String, dynamic> json) =>
    ProductArguments(id: json['id'] as String);

Map<String, dynamic> _$ProductArgumentsToJson(ProductArguments instance) =>
    <String, dynamic>{'id': instance.id};
