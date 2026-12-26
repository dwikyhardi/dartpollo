import 'package:test/test.dart';

import '../../helpers.dart';

void main() {
  group('On enums', () {
    test(
      'Should correctly proceed enum fields with `kw` prefix',
      () => testGenerator(
        query: query,
        schema: r'''
          type Query {
            articles(titleWhere: ArticleTitleWhereConditions): [Article!]
          }
          
          input ArticleTitleWhereConditions {
            operator: SQLOperator
            value: String
          }
          
          type Article {
            id: ID!
            title: String!
          }
          
          enum SQLOperator {
            EQ
            IN
          }
        ''',
        generatedFile: generatedFile,
      ),
    );
  });
}

const query = r'''
  query SearchArticles($titleWhere: ArticleTitleWhereConditions) {
    articles(titleWhere: $titleWhere) {
        id
        title
    }
  }
''';

const generatedFile = r'''// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

// dart format off
import 'package:equatable/equatable.dart';import 'package:gql/ast.dart';import 'package:json_annotation/json_annotation.dart';part '**.graphql.g.dart';@JsonSerializable(explicitToJson: true) class SearchArticles$Query$Article extends JsonSerializable with EquatableMixin {SearchArticles$Query$Article();

factory SearchArticles$Query$Article.fromJson(Map<String, dynamic> json) => _$SearchArticles$Query$ArticleFromJson(json);

late String id;

late String title;

@override List<Object?> get props => [id, title];

@override Map<String, dynamic> toJson() => _$SearchArticles$Query$ArticleToJson(this);

}
@JsonSerializable(explicitToJson: true) class SearchArticles$Query extends JsonSerializable with EquatableMixin {SearchArticles$Query();

factory SearchArticles$Query.fromJson(Map<String, dynamic> json) => _$SearchArticles$QueryFromJson(json);

List<SearchArticles$Query$Article>? articles;

@override List<Object?> get props => [articles];

@override Map<String, dynamic> toJson() => _$SearchArticles$QueryToJson(this);

}
@JsonSerializable(explicitToJson: true) class ArticleTitleWhereConditions extends JsonSerializable with EquatableMixin {ArticleTitleWhereConditions({this.kw$operator, this.value, });

factory ArticleTitleWhereConditions.fromJson(Map<String, dynamic> json) => _$ArticleTitleWhereConditionsFromJson(json);

@JsonKey(name: 'operator', unknownEnumValue: SQLOperator.unknown) SQLOperator? kw$operator;

String? value;

@override List<Object?> get props => [kw$operator, value];

@override Map<String, dynamic> toJson() => _$ArticleTitleWhereConditionsToJson(this);

}
enum SQLOperator {
  @JsonValue('EQ')eq, @JsonValue('IN')kw$IN, @JsonValue('UNKNOWN')unknown, 
}''';
