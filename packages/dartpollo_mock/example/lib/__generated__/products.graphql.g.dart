// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'products.graphql.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Products$Query$Product _$Products$Query$ProductFromJson(
  Map<String, dynamic> json,
) => Products$Query$Product()
  ..id = json['id'] as String
  ..name = json['name'] as String
  ..price = (json['price'] as num).toDouble()
  ..stock = $enumDecode(
    _$StockEnumMap,
    json['stock'],
    unknownValue: Stock.unknown,
  );

Map<String, dynamic> _$Products$Query$ProductToJson(
  Products$Query$Product instance,
) => <String, dynamic>{
  'id': instance.id,
  'name': instance.name,
  'price': instance.price,
  'stock': _$StockEnumMap[instance.stock]!,
};

const _$StockEnumMap = {
  Stock.available: 'AVAILABLE',
  Stock.low: 'LOW',
  Stock.soldOut: 'SOLD_OUT',
  Stock.unknown: 'UNKNOWN',
};

Products$Query _$Products$QueryFromJson(Map<String, dynamic> json) =>
    Products$Query()
      ..products = (json['products'] as List<dynamic>)
          .map(
            (e) => Products$Query$Product.fromJson(e as Map<String, dynamic>),
          )
          .toList();

Map<String, dynamic> _$Products$QueryToJson(Products$Query instance) =>
    <String, dynamic>{
      'products': instance.products.map((e) => e.toJson()).toList(),
    };

ProductsArguments _$ProductsArgumentsFromJson(Map<String, dynamic> json) =>
    ProductsArguments(
      stock: $enumDecodeNullable(
        _$StockEnumMap,
        json['stock'],
        unknownValue: Stock.unknown,
      ),
      limit: (json['limit'] as num?)?.toInt(),
    );

Map<String, dynamic> _$ProductsArgumentsToJson(ProductsArguments instance) =>
    <String, dynamic>{
      'stock': _$StockEnumMap[instance.stock],
      'limit': instance.limit,
    };
