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
