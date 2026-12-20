// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'add_review.graphql.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

AddReview$Mutation$Review _$AddReview$Mutation$ReviewFromJson(
  Map<String, dynamic> json,
) => AddReview$Mutation$Review()
  ..id = json['id'] as String
  ..rating = (json['rating'] as num).toInt();

Map<String, dynamic> _$AddReview$Mutation$ReviewToJson(
  AddReview$Mutation$Review instance,
) => <String, dynamic>{'id': instance.id, 'rating': instance.rating};

AddReview$Mutation _$AddReview$MutationFromJson(Map<String, dynamic> json) =>
    AddReview$Mutation()
      ..addReview = AddReview$Mutation$Review.fromJson(
        json['addReview'] as Map<String, dynamic>,
      );

Map<String, dynamic> _$AddReview$MutationToJson(AddReview$Mutation instance) =>
    <String, dynamic>{'addReview': instance.addReview.toJson()};

AddReviewInput _$AddReviewInputFromJson(Map<String, dynamic> json) =>
    AddReviewInput(
      productId: json['productId'] as String,
      author: json['author'] as String,
      rating: (json['rating'] as num).toInt(),
      text: json['text'] as String?,
    );

Map<String, dynamic> _$AddReviewInputToJson(AddReviewInput instance) =>
    <String, dynamic>{
      'productId': instance.productId,
      'author': instance.author,
      'rating': instance.rating,
      'text': instance.text,
    };

AddReviewArguments _$AddReviewArgumentsFromJson(Map<String, dynamic> json) =>
    AddReviewArguments(
      input: AddReviewInput.fromJson(json['input'] as Map<String, dynamic>),
    );

Map<String, dynamic> _$AddReviewArgumentsToJson(AddReviewArguments instance) =>
    <String, dynamic>{'input': instance.input.toJson()};
