import 'package:dartpollo_generator/generator/data/data.dart';
import 'package:dartpollo_generator/generator/data/enum_value_definition.dart';
import 'package:test/test.dart';

import '../helpers.dart';

void main() {
  group('On subscription', () {
    test(
      'Should process subscription',
      () => testGenerator(
        query: query,
        schema: r'''
          schema {
            query: Query
            subscription: Subscription
          }
          
          type Call {
            callID: CallID!
            localAddress: String!
            remoteAddress: String!
            callState: CallState!
          }
          
          enum CallState {
            Offered
            Ringing
            Connecting
            Connected
            Initiated
            Ringback
            Disconnected
          }
          
          type User {
            firstName: String!
            lastName: String!
            middleName: String
            userType: UserType!
          }
          
          type CallID {
            id: Int!
          }
          
          enum UserType {
            UserManager
            UserTechLead
            UserDev
            UserQA
          }
          
          type Query {
            user(userID: String!, midName: String): User!
            allCalls: [Call!]!
          }
          
          type Subscription {
            newUser: User!
          }
        ''',
        libraryDefinition: libraryDefinition,
        generatedFile: generatedFile,
      ),
    );
  });
}

const query = r'''
  subscription NewUserSub {
    newUser {
      firstName
      lastName
      userType
    }
  }
''';

final LibraryDefinition libraryDefinition = LibraryDefinition(
  basename: r'**.graphql',
  queries: [
    QueryDefinition(
      name: QueryName(name: r'NewUserSub$_Subscription'),
      operationName: r'NewUserSub',
      classes: [
        EnumDefinition(
          name: EnumName(name: r'UserType'),
          values: [
            EnumValueDefinition(name: EnumValueName(name: r'UserManager')),
            EnumValueDefinition(name: EnumValueName(name: r'UserTechLead')),
            EnumValueDefinition(name: EnumValueName(name: r'UserDev')),
            EnumValueDefinition(name: EnumValueName(name: r'UserQA')),
            EnumValueDefinition(name: EnumValueName(name: r'UNKNOWN')),
          ],
        ),
        ClassDefinition(
          name: ClassName(name: r'NewUserSub$_Subscription$_User'),
          properties: [
            ClassProperty(
              type: DartTypeName(name: r'String', isNonNull: true),
              name: const ClassPropertyName(name: r'firstName'),
            ),
            ClassProperty(
              type: DartTypeName(name: r'String', isNonNull: true),
              name: const ClassPropertyName(name: r'lastName'),
            ),
            ClassProperty(
              type: TypeName(name: r'UserType', isNonNull: true),
              name: const ClassPropertyName(name: r'userType'),
              annotations: const [
                r'JsonKey(unknownEnumValue: UserType.unknown)',
              ],
            ),
          ],
          typeNameField: const ClassPropertyName(name: r'__typename'),
        ),
        ClassDefinition(
          name: ClassName(name: r'NewUserSub$_Subscription'),
          properties: [
            ClassProperty(
              type: TypeName(
                name: r'NewUserSub$_Subscription$_User',
                isNonNull: true,
              ),
              name: const ClassPropertyName(name: r'newUser'),
            ),
          ],
          typeNameField: const ClassPropertyName(name: r'__typename'),
        ),
      ],
      suffix: r'Subscription',
    ),
  ],
);

const generatedFile = r'''// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

// dart format off
import 'package:equatable/equatable.dart';import 'package:gql/ast.dart';import 'package:json_annotation/json_annotation.dart';part '**.graphql.g.dart';@JsonSerializable(explicitToJson: true) class NewUserSub$Subscription$User extends JsonSerializable with EquatableMixin {NewUserSub$Subscription$User();

factory NewUserSub$Subscription$User.fromJson(Map<String, dynamic> json) => _$NewUserSub$Subscription$UserFromJson(json);

late String firstName;

late String lastName;

@JsonKey(unknownEnumValue: UserType.unknown) late UserType userType;

@override List<Object?> get props => [firstName, lastName, userType];

@override Map<String, dynamic> toJson() => _$NewUserSub$Subscription$UserToJson(this);

}
@JsonSerializable(explicitToJson: true) class NewUserSub$Subscription extends JsonSerializable with EquatableMixin {NewUserSub$Subscription();

factory NewUserSub$Subscription.fromJson(Map<String, dynamic> json) => _$NewUserSub$SubscriptionFromJson(json);

late NewUserSub$Subscription$User newUser;

@override List<Object?> get props => [newUser];

@override Map<String, dynamic> toJson() => _$NewUserSub$SubscriptionToJson(this);

}
enum UserType {
  @JsonValue('UserManager')userManager, @JsonValue('UserTechLead')userTechLead, @JsonValue('UserDev')userDev, @JsonValue('UserQA')userQA, @JsonValue('UNKNOWN')unknown, 
}''';
