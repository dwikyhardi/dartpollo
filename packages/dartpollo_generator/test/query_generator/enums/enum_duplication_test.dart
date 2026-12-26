import 'package:dartpollo_generator/generator/data/data.dart';
import 'package:dartpollo_generator/generator/data/enum_value_definition.dart';
import 'package:test/test.dart';

import '../../helpers.dart';

void main() {
  group('Enum duplication', () {
    test(
      'Enum duplication should be properly handeled',
      () => testGenerator(
        query: query,
        namingScheme: 'pathedWithFields',
        schema: r'''
          schema {
            query: Query
          }
          
          type Query {
            q: QueryResponse
            qList: [QueryResponse]
          }
          
          type QueryResponse {
            e: MyEnum
          }
          
          enum MyEnum {
            A
            B
          }
        ''',
        libraryDefinition: libraryDefinition,
        generatedFile: generatedFile,
        sourceAssetsMap: {
          'a|queries/another_query.graphql': anotherQuery,
        },
      ),
    );
  });
}

const query = r'''
  query custom {
    q {
      e
    }
  }
''';

const anotherQuery = r'''
  query customList {
    qList {
      e
    }
  }
''';

final LibraryDefinition libraryDefinition = LibraryDefinition(
  basename: r'**.graphql',
  queries: [
    QueryDefinition(
      name: QueryName(name: r'Custom$_Query'),
      operationName: r'custom',
      classes: [
        EnumDefinition(
          name: EnumName(name: r'MyEnum'),
          values: [
            EnumValueDefinition(name: EnumValueName(name: r'A')),
            EnumValueDefinition(name: EnumValueName(name: r'B')),
            EnumValueDefinition(name: EnumValueName(name: r'UNKNOWN')),
          ],
        ),
        ClassDefinition(
          name: ClassName(name: r'Custom$_Query$_q'),
          properties: [
            ClassProperty(
              type: TypeName(name: r'MyEnum'),
              name: const ClassPropertyName(name: r'e'),
              annotations: const [r'JsonKey(unknownEnumValue: MyEnum.unknown)'],
            ),
          ],
          typeNameField: const ClassPropertyName(name: r'__typename'),
        ),
        ClassDefinition(
          name: ClassName(name: r'Custom$_Query'),
          properties: [
            ClassProperty(
              type: TypeName(name: r'Custom$_Query$_q'),
              name: const ClassPropertyName(name: r'q'),
            ),
          ],
          typeNameField: const ClassPropertyName(name: r'__typename'),
        ),
      ],
    ),
    QueryDefinition(
      name: QueryName(name: r'CustomList$_Query'),
      operationName: r'customList',
      classes: [
        EnumDefinition(
          name: EnumName(name: r'MyEnum'),
          values: [
            EnumValueDefinition(name: EnumValueName(name: r'A')),
            EnumValueDefinition(name: EnumValueName(name: r'B')),
            EnumValueDefinition(name: EnumValueName(name: r'UNKNOWN')),
          ],
        ),
        ClassDefinition(
          name: ClassName(name: r'CustomList$_Query$_qList'),
          properties: [
            ClassProperty(
              type: TypeName(name: r'MyEnum'),
              name: const ClassPropertyName(name: r'e'),
              annotations: const [r'JsonKey(unknownEnumValue: MyEnum.unknown)'],
            ),
          ],
          typeNameField: const ClassPropertyName(name: r'__typename'),
        ),
        ClassDefinition(
          name: ClassName(name: r'CustomList$_Query'),
          properties: [
            ClassProperty(
              type: ListOfTypeName(
                typeName: TypeName(name: r'CustomList$_Query$_qList'),
                isNonNull: false,
              ),
              name: const ClassPropertyName(name: r'qList'),
            ),
          ],
          typeNameField: const ClassPropertyName(name: r'__typename'),
        ),
      ],
    ),
  ],
);

const generatedFile = r'''// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

// dart format off
import 'package:equatable/equatable.dart';import 'package:gql/ast.dart';import 'package:json_annotation/json_annotation.dart';part '**.graphql.g.dart';@JsonSerializable(explicitToJson: true) class CustomList$Query$QList extends JsonSerializable with EquatableMixin {CustomList$Query$QList();

factory CustomList$Query$QList.fromJson(Map<String, dynamic> json) => _$CustomList$Query$QListFromJson(json);

@JsonKey(unknownEnumValue: MyEnum.unknown) MyEnum? e;

@override List<Object?> get props => [e];

@override Map<String, dynamic> toJson() => _$CustomList$Query$QListToJson(this);

}
@JsonSerializable(explicitToJson: true) class CustomList$Query extends JsonSerializable with EquatableMixin {CustomList$Query();

factory CustomList$Query.fromJson(Map<String, dynamic> json) => _$CustomList$QueryFromJson(json);

List<CustomList$Query$QList?>? qList;

@override List<Object?> get props => [qList];

@override Map<String, dynamic> toJson() => _$CustomList$QueryToJson(this);

}
@JsonSerializable(explicitToJson: true) class Custom$Query$Q extends JsonSerializable with EquatableMixin {Custom$Query$Q();

factory Custom$Query$Q.fromJson(Map<String, dynamic> json) => _$Custom$Query$QFromJson(json);

@JsonKey(unknownEnumValue: MyEnum.unknown) MyEnum? e;

@override List<Object?> get props => [e];

@override Map<String, dynamic> toJson() => _$Custom$Query$QToJson(this);

}
@JsonSerializable(explicitToJson: true) class Custom$Query extends JsonSerializable with EquatableMixin {Custom$Query();

factory Custom$Query.fromJson(Map<String, dynamic> json) => _$Custom$QueryFromJson(json);

Custom$Query$Q? q;

@override List<Object?> get props => [q];

@override Map<String, dynamic> toJson() => _$Custom$QueryToJson(this);

}
enum MyEnum {
  @JsonValue('A')a, @JsonValue('B')b, @JsonValue('UNKNOWN')unknown, 
}''';
