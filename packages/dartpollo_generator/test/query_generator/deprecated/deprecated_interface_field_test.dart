import 'package:dartpollo_generator/generator/data/data.dart';
import 'package:test/test.dart';

import '../../helpers.dart';

void main() {
  group('On interfaces', () {
    test(
      'On interfaces',
      () => testGenerator(
        query: query,
        schema: graphQLSchema,
        libraryDefinition: libraryDefinition,
        generatedFile: generatedFile,
      ),
    );
  });
}

const query = r'''
  query custom($id: ID!) {
    nodeById(id: $id) {
      id
      deprecatedField
      ... on User {
        ...UserFrag
      }
      ... on ChatMessage {
        message
        user {
          ...UserFrag
        }
      }
    }
  }
  
  fragment UserFrag on User {
    id
    username
  }
''';

// https://graphql-code-generator.com/#live-demo
const String graphQLSchema = r'''
  scalar String
  scalar ID
  
  schema {
    query: Query
  }
  
  type Query {
    nodeById(id: ID!): Node
  }
  
  interface Node {
    id: ID!
    deprecatedField: String @deprecated(reason: "deprecated interface field")
  }
  
  type User implements Node {
    id: ID!
    username: String!
    deprecatedField: String
  }
  
  type ChatMessage implements Node {
    id: ID!
    message: String!
    user: User!
  }
''';

final LibraryDefinition libraryDefinition = LibraryDefinition(
  basename: r'**.graphql',
  queries: [
    QueryDefinition(
      name: QueryName(name: r'Custom$_Query'),
      operationName: r'custom',
      classes: [
        ClassDefinition(
          name: ClassName(name: r'Custom$_Query$_Node$_User'),
          extension: ClassName(name: r'Custom$_Query$_Node'),
          mixins: [FragmentName(name: r'UserFragMixin')],
          typeNameField: const ClassPropertyName(name: r'__typename'),
        ),
        ClassDefinition(
          name: ClassName(name: r'Custom$_Query$_Node$_ChatMessage$_User'),
          mixins: [FragmentName(name: r'UserFragMixin')],
          typeNameField: const ClassPropertyName(name: r'__typename'),
        ),
        ClassDefinition(
          name: ClassName(name: r'Custom$_Query$_Node$_ChatMessage'),
          properties: [
            ClassProperty(
              type: DartTypeName(name: r'String', isNonNull: true),
              name: const ClassPropertyName(name: r'message'),
            ),
            ClassProperty(
              type: TypeName(
                name: r'Custom$_Query$_Node$_ChatMessage$_User',
                isNonNull: true,
              ),
              name: const ClassPropertyName(name: r'user'),
            ),
          ],
          extension: ClassName(name: r'Custom$_Query$_Node'),
          typeNameField: const ClassPropertyName(name: r'__typename'),
        ),
        ClassDefinition(
          name: ClassName(name: r'Custom$_Query$_Node'),
          properties: [
            ClassProperty(
              type: DartTypeName(name: r'String', isNonNull: true),
              name: const ClassPropertyName(name: r'id'),
            ),
            ClassProperty(
              type: DartTypeName(name: r'String'),
              name: const ClassPropertyName(name: r'deprecatedField'),
              annotations: const [
                r'''Deprecated('deprecated interface field')''',
              ],
            ),
          ],
          factoryPossibilities: {
            r'User': ClassName(name: r'Custom$_Query$_Node$_User'),
            r'ChatMessage': ClassName(
              name: r'Custom$_Query$_Node$_ChatMessage',
            ),
          },
          typeNameField: const ClassPropertyName(name: r'__typename'),
        ),
        ClassDefinition(
          name: ClassName(name: r'Custom$_Query'),
          properties: [
            ClassProperty(
              type: TypeName(name: r'Custom$_Query$_Node'),
              name: const ClassPropertyName(name: r'nodeById'),
            ),
          ],
          typeNameField: const ClassPropertyName(name: r'__typename'),
        ),
        FragmentClassDefinition(
          name: FragmentName(name: r'UserFragMixin'),
          properties: [
            ClassProperty(
              type: DartTypeName(name: r'String', isNonNull: true),
              name: const ClassPropertyName(name: r'id'),
            ),
            ClassProperty(
              type: DartTypeName(name: r'String', isNonNull: true),
              name: const ClassPropertyName(name: r'username'),
            ),
          ],
        ),
      ],
      inputs: [
        QueryInput(
          type: DartTypeName(name: r'String', isNonNull: true),
          name: const QueryInputName(name: r'id'),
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
import 'package:equatable/equatable.dart';import 'package:gql/ast.dart';import 'package:json_annotation/json_annotation.dart';part '**.graphql.g.dart';mixin UserFragMixin {
  late String id;
late String username;
}@JsonSerializable(explicitToJson: true) class Custom$Query$Node$User extends Custom$Query$Node with EquatableMixin,UserFragMixin {Custom$Query$Node$User();

factory Custom$Query$Node$User.fromJson(Map<String, dynamic> json) => _$Custom$Query$Node$UserFromJson(json);

@override List<Object?> get props => [...super.props, id, username];

@override Map<String, dynamic> toJson() => _$Custom$Query$Node$UserToJson(this);

}
@JsonSerializable(explicitToJson: true) class Custom$Query$Node$ChatMessage$User extends JsonSerializable with EquatableMixin,UserFragMixin {Custom$Query$Node$ChatMessage$User();

factory Custom$Query$Node$ChatMessage$User.fromJson(Map<String, dynamic> json) => _$Custom$Query$Node$ChatMessage$UserFromJson(json);

@override List<Object?> get props => [id, username];

@override Map<String, dynamic> toJson() => _$Custom$Query$Node$ChatMessage$UserToJson(this);

}
@JsonSerializable(explicitToJson: true) class Custom$Query$Node$ChatMessage extends Custom$Query$Node with EquatableMixin {Custom$Query$Node$ChatMessage();

factory Custom$Query$Node$ChatMessage.fromJson(Map<String, dynamic> json) => _$Custom$Query$Node$ChatMessageFromJson(json);

late String message;

late Custom$Query$Node$ChatMessage$User user;

@override List<Object?> get props => [...super.props, message, user];

@override Map<String, dynamic> toJson() => _$Custom$Query$Node$ChatMessageToJson(this);

}
@JsonSerializable(explicitToJson: true) class Custom$Query$Node extends JsonSerializable with EquatableMixin {Custom$Query$Node();

factory Custom$Query$Node.fromJson(Map<String, dynamic> json) {switch (json['__typename'].toString()) {
      case r'User':
        return Custom$Query$Node$User.fromJson(json);
      case r'ChatMessage':
        return Custom$Query$Node$ChatMessage.fromJson(json);
      default:
    }
    return _$Custom$Query$NodeFromJson(json);
}

late String id;

@Deprecated('deprecated interface field') String? deprecatedField;

@override List<Object?> get props => [id, deprecatedField];

@override Map<String, dynamic> toJson() {switch ($$typename) {
      case r'User':
        return (this as Custom$Query$Node$User).toJson();
      case r'ChatMessage':
        return (this as Custom$Query$Node$ChatMessage).toJson();
      default:
    }
    return _$Custom$Query$NodeToJson(this);
}
}
@JsonSerializable(explicitToJson: true) class Custom$Query extends JsonSerializable with EquatableMixin {Custom$Query();

factory Custom$Query.fromJson(Map<String, dynamic> json) => _$Custom$QueryFromJson(json);

Custom$Query$Node? nodeById;

@override List<Object?> get props => [nodeById];

@override Map<String, dynamic> toJson() => _$Custom$QueryToJson(this);

}
''';
