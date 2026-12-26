import 'package:build/build.dart';
import 'package:build_test/build_test.dart';
import 'package:dartpollo_generator/builder.dart';
import 'package:dartpollo_generator/generator/data/data.dart';
import 'package:test/test.dart';

import '../helpers.dart';

void main() {
  group('On query generation', () {
    test(
      'Appends typename',
      () => testGenerator(
        appendTypeName: true,
        namingScheme: 'pathedWithFields',
        query: r'''
              query custom {
                q {
                  e
                }
              }
            ''',
        schema: r'''
            schema {
              query: QueryRoot
            }
            
            type QueryRoot {
              q: QueryResponse
            }
            
            type QueryResponse {
              e: String
            }
            ''',
        libraryDefinition: LibraryDefinition(
          basename: r'**.graphql',
          queries: [
            QueryDefinition(
              name: QueryName(name: r'Custom$_QueryRoot'),
              operationName: r'custom',
              classes: [
                ClassDefinition(
                  name: ClassName(name: r'Custom$_QueryRoot$_q'),
                  properties: [
                    ClassProperty(
                      type: DartTypeName(name: r'String'),
                      name: const ClassPropertyName(name: r'e'),
                    ),
                    ClassProperty(
                      type: TypeName(name: r'String'),
                      name: const ClassPropertyName(name: r'__typename'),
                      annotations: const [r'''JsonKey(name: '__typename')'''],
                      isResolveType: true,
                    ),
                  ],
                  typeNameField: const ClassPropertyName(name: r'__typename'),
                ),
                ClassDefinition(
                  name: ClassName(name: r'Custom$_QueryRoot'),
                  properties: [
                    ClassProperty(
                      type: TypeName(name: r'Custom$_QueryRoot$_q'),
                      name: const ClassPropertyName(name: r'q'),
                    ),
                    ClassProperty(
                      type: TypeName(name: r'String'),
                      name: const ClassPropertyName(name: r'__typename'),
                      annotations: const [r'''JsonKey(name: '__typename')'''],
                      isResolveType: true,
                    ),
                  ],
                  typeNameField: const ClassPropertyName(name: r'__typename'),
                ),
              ],
            ),
          ],
        ),
        generatedFile: r'''// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

// dart format off
import 'package:equatable/equatable.dart';import 'package:gql/ast.dart';import 'package:json_annotation/json_annotation.dart';part '**.graphql.g.dart';@JsonSerializable(explicitToJson: true) class Custom$QueryRoot$Q extends JsonSerializable with EquatableMixin {Custom$QueryRoot$Q();

factory Custom$QueryRoot$Q.fromJson(Map<String, dynamic> json) => _$Custom$QueryRoot$QFromJson(json);

String? e;

@JsonKey(name: '__typename') String? $$typename;

@override List<Object?> get props => [e, $$typename];

@override Map<String, dynamic> toJson() => _$Custom$QueryRoot$QToJson(this);

}
@JsonSerializable(explicitToJson: true) class Custom$QueryRoot extends JsonSerializable with EquatableMixin {Custom$QueryRoot();

factory Custom$QueryRoot.fromJson(Map<String, dynamic> json) => _$Custom$QueryRootFromJson(json);

Custom$QueryRoot$Q? q;

@JsonKey(name: '__typename') String? $$typename;

@override List<Object?> get props => [q, $$typename];

@override Map<String, dynamic> toJson() => _$Custom$QueryRootToJson(this);

}
''',
      ),
    );

    test(
      'Do not appends typename if it exist',
      () => testGenerator(
        appendTypeName: true,
        namingScheme: 'pathedWithFields',
        query: r'''
              query custom {
                q {
                  e
                  __typename
                }
                __typename
              }
            ''',
        schema: r'''
            schema {
              query: QueryRoot
            }
            
            type QueryRoot {
              q: QueryResponse
            }
            
            type QueryResponse {
              e: String
            }
            ''',
        libraryDefinition: LibraryDefinition(
          basename: r'**.graphql',
          queries: [
            QueryDefinition(
              name: QueryName(name: r'Custom$_QueryRoot'),
              operationName: r'custom',
              classes: [
                ClassDefinition(
                  name: ClassName(name: r'Custom$_QueryRoot$_q'),
                  properties: [
                    ClassProperty(
                      type: DartTypeName(name: r'String'),
                      name: const ClassPropertyName(name: r'e'),
                    ),
                    ClassProperty(
                      type: TypeName(name: r'String'),
                      name: const ClassPropertyName(name: r'__typename'),
                      annotations: const [r'''JsonKey(name: '__typename')'''],
                      isResolveType: true,
                    ),
                  ],
                  typeNameField: const ClassPropertyName(name: r'__typename'),
                ),
                ClassDefinition(
                  name: ClassName(name: r'Custom$_QueryRoot'),
                  properties: [
                    ClassProperty(
                      type: TypeName(name: r'Custom$_QueryRoot$_q'),
                      name: const ClassPropertyName(name: r'q'),
                    ),
                    ClassProperty(
                      type: TypeName(name: r'String'),
                      name: const ClassPropertyName(name: r'__typename'),
                      annotations: const [r'''JsonKey(name: '__typename')'''],
                      isResolveType: true,
                    ),
                  ],
                  typeNameField: const ClassPropertyName(name: r'__typename'),
                ),
              ],
            ),
          ],
        ),
        generatedFile: r'''// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

// dart format off
import 'package:equatable/equatable.dart';import 'package:gql/ast.dart';import 'package:json_annotation/json_annotation.dart';part '**.graphql.g.dart';@JsonSerializable(explicitToJson: true) class Custom$QueryRoot$Q extends JsonSerializable with EquatableMixin {Custom$QueryRoot$Q();

factory Custom$QueryRoot$Q.fromJson(Map<String, dynamic> json) => _$Custom$QueryRoot$QFromJson(json);

String? e;

@JsonKey(name: '__typename') String? $$typename;

@override List<Object?> get props => [e, $$typename];

@override Map<String, dynamic> toJson() => _$Custom$QueryRoot$QToJson(this);

}
@JsonSerializable(explicitToJson: true) class Custom$QueryRoot extends JsonSerializable with EquatableMixin {Custom$QueryRoot();

factory Custom$QueryRoot.fromJson(Map<String, dynamic> json) => _$Custom$QueryRootFromJson(json);

Custom$QueryRoot$Q? q;

@JsonKey(name: '__typename') String? $$typename;

@override List<Object?> get props => [q, $$typename];

@override Map<String, dynamic> toJson() => _$Custom$QueryRootToJson(this);

}
''',
      ),
    );

    test(
      'Appends typename on fragment',
      () => testGenerator(
        appendTypeName: true,
        namingScheme: 'pathedWithFields',
        query: r'''
              query custom {
                q {
                  ...QueryResponse
                }
              }
              
              fragment QueryResponse on QueryResponse {
                e
              }
            ''',
        schema: r'''
            schema {
              query: QueryRoot
            }
            
            type QueryRoot {
              q: QueryResponse
            }
            
            type QueryResponse {
              e: String
            }
            ''',
        libraryDefinition: LibraryDefinition(
          basename: r'**.graphql',
          queries: [
            QueryDefinition(
              name: QueryName(name: r'Custom$_QueryRoot'),
              operationName: r'custom',
              classes: [
                ClassDefinition(
                  name: ClassName(name: r'Custom$_QueryRoot$_q'),
                  properties: [
                    ClassProperty(
                      type: TypeName(name: r'String'),
                      name: const ClassPropertyName(name: r'__typename'),
                      annotations: const [r'''JsonKey(name: '__typename')'''],
                      isResolveType: true,
                    ),
                  ],
                  mixins: [FragmentName(name: r'QueryResponseMixin')],
                  typeNameField: const ClassPropertyName(name: r'__typename'),
                ),
                ClassDefinition(
                  name: ClassName(name: r'Custom$_QueryRoot'),
                  properties: [
                    ClassProperty(
                      type: TypeName(name: r'Custom$_QueryRoot$_q'),
                      name: const ClassPropertyName(name: r'q'),
                    ),
                    ClassProperty(
                      type: TypeName(name: r'String'),
                      name: const ClassPropertyName(name: r'__typename'),
                      annotations: const [r'''JsonKey(name: '__typename')'''],
                      isResolveType: true,
                    ),
                  ],
                  typeNameField: const ClassPropertyName(name: r'__typename'),
                ),
                FragmentClassDefinition(
                  name: FragmentName(name: r'QueryResponseMixin'),
                  properties: [
                    ClassProperty(
                      type: DartTypeName(name: r'String'),
                      name: const ClassPropertyName(name: r'e'),
                    ),
                    ClassProperty(
                      type: TypeName(name: r'String'),
                      name: const ClassPropertyName(name: r'__typename'),
                      annotations: const [r'''JsonKey(name: '__typename')'''],
                      isResolveType: true,
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        generatedFile: r'''// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

// dart format off
import 'package:equatable/equatable.dart';import 'package:gql/ast.dart';import 'package:json_annotation/json_annotation.dart';part '**.graphql.g.dart';mixin QueryResponseMixin {
  String? e;
@JsonKey(name: '__typename')
String? $$typename;
}@JsonSerializable(explicitToJson: true) class Custom$QueryRoot$Q extends JsonSerializable with EquatableMixin,QueryResponseMixin {Custom$QueryRoot$Q();

factory Custom$QueryRoot$Q.fromJson(Map<String, dynamic> json) => _$Custom$QueryRoot$QFromJson(json);

@JsonKey(name: '__typename') String? $$typename;

@override List<Object?> get props => [e, $$typename];

@override Map<String, dynamic> toJson() => _$Custom$QueryRoot$QToJson(this);

}
@JsonSerializable(explicitToJson: true) class Custom$QueryRoot extends JsonSerializable with EquatableMixin {Custom$QueryRoot();

factory Custom$QueryRoot.fromJson(Map<String, dynamic> json) => _$Custom$QueryRootFromJson(json);

Custom$QueryRoot$Q? q;

@JsonKey(name: '__typename') String? $$typename;

@override List<Object?> get props => [q, $$typename];

@override Map<String, dynamic> toJson() => _$Custom$QueryRootToJson(this);

}
''',
      ),
    );

    test(
      'Appends typename on union',
      () => testGenerator(
        appendTypeName: true,
        namingScheme: 'pathedWithFields',
        query: r'''
              query custom {
                q {
                  ... on TypeA { 
                    a
                  }, 
                  ... on TypeB { 
                    b
                  }
                }
              }
            ''',
        schema: r'''
            schema {
              query: QueryRoot
            }
            
            type QueryRoot {
              q: SomeUnion
            }
            
            union SomeUnion = TypeA | TypeB
            
            type TypeA {
              a: Int
            }
            
            type TypeB {
              b: Int
            }
            ''',
        libraryDefinition: LibraryDefinition(
          basename: r'**.graphql',
          queries: [
            QueryDefinition(
              name: QueryName(name: r'Custom$_QueryRoot'),
              operationName: r'custom',
              classes: [
                ClassDefinition(
                  name: ClassName(name: r'Custom$_QueryRoot$_q$_typeA'),
                  properties: [
                    ClassProperty(
                      type: DartTypeName(name: r'int'),
                      name: const ClassPropertyName(name: r'a'),
                    ),
                    ClassProperty(
                      type: TypeName(name: r'String'),
                      name: const ClassPropertyName(name: r'__typename'),
                      annotations: const [r'''JsonKey(name: '__typename')'''],
                      isResolveType: true,
                    ),
                  ],
                  extension: ClassName(name: r'Custom$_QueryRoot$_q'),
                  typeNameField: const ClassPropertyName(name: r'__typename'),
                ),
                ClassDefinition(
                  name: ClassName(name: r'Custom$_QueryRoot$_q$_typeB'),
                  properties: [
                    ClassProperty(
                      type: DartTypeName(name: r'int'),
                      name: const ClassPropertyName(name: r'b'),
                    ),
                    ClassProperty(
                      type: TypeName(name: r'String'),
                      name: const ClassPropertyName(name: r'__typename'),
                      annotations: const [r'''JsonKey(name: '__typename')'''],
                      isResolveType: true,
                    ),
                  ],
                  extension: ClassName(name: r'Custom$_QueryRoot$_q'),
                  typeNameField: const ClassPropertyName(name: r'__typename'),
                ),
                ClassDefinition(
                  name: ClassName(name: r'Custom$_QueryRoot$_q'),
                  properties: [
                    ClassProperty(
                      type: TypeName(name: r'String'),
                      name: const ClassPropertyName(name: r'__typename'),
                      annotations: const [r'''JsonKey(name: '__typename')'''],
                      isResolveType: true,
                    ),
                  ],
                  factoryPossibilities: {
                    r'TypeA': ClassName(name: r'Custom$_QueryRoot$_q$_TypeA'),
                    r'TypeB': ClassName(name: r'Custom$_QueryRoot$_q$_TypeB'),
                  },
                  typeNameField: const ClassPropertyName(name: r'__typename'),
                ),
                ClassDefinition(
                  name: ClassName(name: r'Custom$_QueryRoot'),
                  properties: [
                    ClassProperty(
                      type: TypeName(name: r'Custom$_QueryRoot$_q'),
                      name: const ClassPropertyName(name: r'q'),
                    ),
                    ClassProperty(
                      type: TypeName(name: r'String'),
                      name: const ClassPropertyName(name: r'__typename'),
                      annotations: const [r'''JsonKey(name: '__typename')'''],
                      isResolveType: true,
                    ),
                  ],
                  typeNameField: const ClassPropertyName(name: r'__typename'),
                ),
              ],
            ),
          ],
        ),
        generatedFile: r'''// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

// dart format off
import 'package:equatable/equatable.dart';import 'package:gql/ast.dart';import 'package:json_annotation/json_annotation.dart';part '**.graphql.g.dart';@JsonSerializable(explicitToJson: true) class Custom$QueryRoot$Q$TypeA extends Custom$QueryRoot$Q with EquatableMixin {Custom$QueryRoot$Q$TypeA();

factory Custom$QueryRoot$Q$TypeA.fromJson(Map<String, dynamic> json) => _$Custom$QueryRoot$Q$TypeAFromJson(json);

int? a;

@JsonKey(name: '__typename') @override String? $$typename;

@override List<Object?> get props => [...super.props, a, $$typename];

@override Map<String, dynamic> toJson() => _$Custom$QueryRoot$Q$TypeAToJson(this);

}
@JsonSerializable(explicitToJson: true) class Custom$QueryRoot$Q$TypeB extends Custom$QueryRoot$Q with EquatableMixin {Custom$QueryRoot$Q$TypeB();

factory Custom$QueryRoot$Q$TypeB.fromJson(Map<String, dynamic> json) => _$Custom$QueryRoot$Q$TypeBFromJson(json);

int? b;

@JsonKey(name: '__typename') @override String? $$typename;

@override List<Object?> get props => [...super.props, b, $$typename];

@override Map<String, dynamic> toJson() => _$Custom$QueryRoot$Q$TypeBToJson(this);

}
@JsonSerializable(explicitToJson: true) class Custom$QueryRoot$Q extends JsonSerializable with EquatableMixin {Custom$QueryRoot$Q();

factory Custom$QueryRoot$Q.fromJson(Map<String, dynamic> json) {switch (json['__typename'].toString()) {
      case r'TypeA':
        return Custom$QueryRoot$Q$TypeA.fromJson(json);
      case r'TypeB':
        return Custom$QueryRoot$Q$TypeB.fromJson(json);
      default:
    }
    return _$Custom$QueryRoot$QFromJson(json);
}

@JsonKey(name: '__typename') String? $$typename;

@override List<Object?> get props => [$$typename];

@override Map<String, dynamic> toJson() {switch ($$typename) {
      case r'TypeA':
        return (this as Custom$QueryRoot$Q$TypeA).toJson();
      case r'TypeB':
        return (this as Custom$QueryRoot$Q$TypeB).toJson();
      default:
    }
    return _$Custom$QueryRoot$QToJson(this);
}
}
@JsonSerializable(explicitToJson: true) class Custom$QueryRoot extends JsonSerializable with EquatableMixin {Custom$QueryRoot();

factory Custom$QueryRoot.fromJson(Map<String, dynamic> json) => _$Custom$QueryRootFromJson(json);

Custom$QueryRoot$Q? q;

@JsonKey(name: '__typename') String? $$typename;

@override List<Object?> get props => [q, $$typename];

@override Map<String, dynamic> toJson() => _$Custom$QueryRootToJson(this);

}
''',
      ),
    );

    test(
      'Appends typename to common fragments',
      () => testGenerator(
        appendTypeName: true,
        query: r'''
          query custom {
            q {
              ...QueryResponse
            }
          }
        ''',
        schema: r'''
          schema {
            query: QueryRoot
          }
          
          type QueryRoot {
            q: QueryResponse
          }
          
          type QueryResponse {
            e: String
          }
        ''',
        libraryDefinition: LibraryDefinition(
          basename: r'**.graphql',
          queries: [
            QueryDefinition(
              name: QueryName(name: r'Custom$_QueryRoot'),
              operationName: r'custom',
              classes: [
                ClassDefinition(
                  name: ClassName(name: r'Custom$_QueryRoot$_QueryResponse'),
                  properties: [
                    ClassProperty(
                      type: TypeName(name: r'String'),
                      name: const ClassPropertyName(name: r'__typename'),
                      annotations: const [r'''JsonKey(name: '__typename')'''],
                      isResolveType: true,
                    ),
                  ],
                  mixins: [FragmentName(name: r'QueryResponseMixin')],
                  typeNameField: const ClassPropertyName(name: r'__typename'),
                ),
                ClassDefinition(
                  name: ClassName(name: r'Custom$_QueryRoot'),
                  properties: [
                    ClassProperty(
                      type: TypeName(name: r'Custom$_QueryRoot$_QueryResponse'),
                      name: const ClassPropertyName(name: r'q'),
                    ),
                    ClassProperty(
                      type: TypeName(name: r'String'),
                      name: const ClassPropertyName(name: r'__typename'),
                      annotations: const [r'''JsonKey(name: '__typename')'''],
                      isResolveType: true,
                    ),
                  ],
                  typeNameField: const ClassPropertyName(name: r'__typename'),
                ),
                FragmentClassDefinition(
                  name: FragmentName(name: r'QueryResponseMixin'),
                  properties: [
                    ClassProperty(
                      type: DartTypeName(name: r'String'),
                      name: const ClassPropertyName(name: r'e'),
                    ),
                    ClassProperty(
                      type: TypeName(name: r'String'),
                      name: const ClassPropertyName(name: r'__typename'),
                      annotations: const [r'''JsonKey(name: '__typename')'''],
                      isResolveType: true,
                    ),
                  ],
                ),
              ],
              generateHelpers: true,
            ),
          ],
        ),
        generatedFile: r'''// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

// dart format off
import 'package:dartpollo/dartpollo.dart';import 'package:equatable/equatable.dart';import 'package:gql/ast.dart';import 'package:json_annotation/json_annotation.dart';part '**.graphql.g.dart';mixin QueryResponseMixin {
  String? e;
@JsonKey(name: '__typename')
String? $$typename;
}@JsonSerializable(explicitToJson: true) class Custom$QueryRoot$QueryResponse extends JsonSerializable with EquatableMixin,QueryResponseMixin {Custom$QueryRoot$QueryResponse();

factory Custom$QueryRoot$QueryResponse.fromJson(Map<String, dynamic> json) => _$Custom$QueryRoot$QueryResponseFromJson(json);

@JsonKey(name: '__typename') String? $$typename;

@override List<Object?> get props => [e, $$typename];

@override Map<String, dynamic> toJson() => _$Custom$QueryRoot$QueryResponseToJson(this);

}
@JsonSerializable(explicitToJson: true) class Custom$QueryRoot extends JsonSerializable with EquatableMixin {Custom$QueryRoot();

factory Custom$QueryRoot.fromJson(Map<String, dynamic> json) => _$Custom$QueryRootFromJson(json);

Custom$QueryRoot$QueryResponse? q;

@JsonKey(name: '__typename') String? $$typename;

@override List<Object?> get props => [q, $$typename];

@override Map<String, dynamic> toJson() => _$Custom$QueryRootToJson(this);

}
final CUSTOM_QUERY_DOCUMENT_OPERATION_NAME = 'custom';
final CUSTOM_QUERY_DOCUMENT = 
DocumentNode(definitions: [OperationDefinitionNode(type: OperationType.query, name: NameNode(value: 'custom'), variableDefinitions: [], directives: [], selectionSet: SelectionSetNode(selections: [FieldNode(name: NameNode(value: 'q'), alias: null, arguments: [], directives: [], selectionSet: SelectionSetNode(selections: [FragmentSpreadNode(name: NameNode(value: 'QueryResponse'), directives: [], ), FieldNode(name: NameNode(value: '__typename'), alias: null, arguments: [], directives: [], selectionSet: null, ), ]), ), FieldNode(name: NameNode(value: '__typename'), alias: null, arguments: [], directives: [], selectionSet: null, ), ]), ), FragmentDefinitionNode(name: NameNode(value: 'QueryResponse'), typeCondition: TypeConditionNode(on: NamedTypeNode(name: NameNode(value: 'QueryResponse'), isNonNull: false, )), directives: [], selectionSet: SelectionSetNode(selections: [FieldNode(name: NameNode(value: 'e'), alias: null, arguments: [], directives: [], selectionSet: null, ), FieldNode(name: NameNode(value: '__typename'), alias: null, arguments: [], directives: [], selectionSet: null, ), ]), ), ])
;class CustomQuery extends GraphQLQuery<Custom$QueryRoot, JsonSerializable> {CustomQuery();

@override final DocumentNode document = CUSTOM_QUERY_DOCUMENT;

@override final String operationName = CUSTOM_QUERY_DOCUMENT_OPERATION_NAME;

@override List<Object?> get props => [document, operationName];

@override Custom$QueryRoot parse(Map<String, dynamic> json) => Custom$QueryRoot.fromJson(json);

}
''',
        builderOptionsMap: {'fragments_glob': '**.frag'},
        sourceAssetsMap: {
          'a|fragment.frag': r'''
          fragment QueryResponse on QueryResponse {
            e
          }
        ''',
        },
        generateHelpers: true,
      ),
    );
  });

  group('One builder for several builds', () {
    const userSchema = '''
      enum Kind { a b }
      type User { id: ID! name(kind: Kind, size: Int): String }
      type Query { user(id: Int): User }
    ''';

    /// The generated code for each operation file, with `append_type_name`.
    Future<List<String>> build(
      GraphQLQueryBuilder builder,
      List<String> queries, {
      String schema = userSchema,
    }) async {
      final result = await testBuilder(
        builder,
        {
          'app|schema.graphql': schema,
          for (final (i, query) in queries.indexed) 'app|lib/$i.graphql': query,
        },
        rootPackage: 'app',
        flattenOutput: true,
      );
      expect(result.succeeded, isTrue);
      return [
        for (final id in result.outputs)
          result.readerWriter.testing.readString(id),
      ];
    }

    GraphQLQueryBuilder builder(List<String> typeNameFields) =>
        GraphQLQueryBuilder(
          BuilderOptions({
            'schema_mapping': [
              for (final (i, field) in typeNameFields.indexed)
                {
                  'schema': 'schema.graphql',
                  'queries_glob': 'lib/$i.graphql',
                  'append_type_name': true,
                  'type_name_field': field,
                },
            ],
          }),
        );

    for (final (what, before, after) in [
      ('argument', '{ user(id: 1) { id } }', '{ user(id: 2) { id } }'),
      (
        'variable default',
        r'query A($i: Int = 1) { user(id: $i) { id } }',
        r'query A($i: Int = 2) { user(id: $i) { id } }',
      ),
      (
        'directive',
        '{ user { id @skip(if: true) } }',
        '{ user { id @skip(if: false) } }',
      ),
      (
        'fragment argument',
        'query A { user { ...F } } fragment F on User { name(size: 1) }',
        'query A { user { ...F } } fragment F on User { name(size: 2) }',
      ),
      (
        'argument from a variable to an enum value with its name',
        r'query A($a: Kind) { user { name(kind: $a) } }',
        r'query A($a: Kind) { user { name(kind: a) } }',
      ),
    ]) {
      test('gives the new document after a changed $what', () async {
        final kept = builder(['__typename']);
        final old = await build(kept, [before]);
        final fresh = await build(builder(['__typename']), [after]);
        expect(fresh, isNot(old));
        expect(await build(kept, [after]), fresh);
      });
    }

    test('keeps the type name field of each mapping', () async {
      const queries = ['{ user { id } }', '{ user { id } }'];
      final kept = builder(['__typename', 'kind']);
      final first = await build(kept, queries);
      expect(first.last, contains("NameNode(value: 'kind')"));
      // Only the schema changes, so the documents come from the cache.
      final second = await build(kept, queries, schema: '$userSchema # new');
      expect(second, first);
    });
  });
}
