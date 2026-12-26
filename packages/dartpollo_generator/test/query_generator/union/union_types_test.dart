import 'package:test/test.dart';

import '../../helpers.dart';

void main() {
  test(
    'On union types',
    () => testGenerator(
      query: query,
      schema: graphQLSchema,
      generatedFile: generatedFile,
    ),
  );
}

const String query = r'''
  query some_query { 
    o { 
      __typename, 
      ... on TypeA { 
        a
        _
        _a
        _a_a
        _a_a_
        _new
        __typename,
      }, 
      ... on TypeB { 
        b
        _
        _b
        _b_b
        _b_b_
        new
        IN
        __typename,
      } 
    } 
  }
''';

const String graphQLSchema = '''
  schema {
    query: SomeObject
  }

  type SomeObject {
    o: SomeUnion
  }
  
  union SomeUnion = TypeA | TypeB
  
  type TypeA {
    a: Int
    _: String
    _a: String
    _a_a: String
    _a_a_: String
    _new: String    
  }
  
  type TypeB {
    b: Int
    _: String
    _b: String
    _b_b: String
    _b_b_: String
    new: String
    IN: String
  }
''';

const generatedFile = r'''// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

// dart format off
import 'package:equatable/equatable.dart';import 'package:gql/ast.dart';import 'package:json_annotation/json_annotation.dart';part '**.graphql.g.dart';@JsonSerializable(explicitToJson: true) class SomeQuery$SomeObject$SomeUnion$TypeA extends SomeQuery$SomeObject$SomeUnion with EquatableMixin {SomeQuery$SomeObject$SomeUnion$TypeA();

factory SomeQuery$SomeObject$SomeUnion$TypeA.fromJson(Map<String, dynamic> json) => _$SomeQuery$SomeObject$SomeUnion$TypeAFromJson(json);

int? a;

@JsonKey(name: '_') String? $;

@JsonKey(name: '_a') String? $a;

@JsonKey(name: '_a_a') String? $aA;

@JsonKey(name: '_a_a_') String? $aA_;

@JsonKey(name: '_new') String? $new;

@JsonKey(name: '__typename') @override String? $$typename;

@override List<Object?> get props => [...super.props, a, $, $a, $aA, $aA_, $new, $$typename];

@override Map<String, dynamic> toJson() => _$SomeQuery$SomeObject$SomeUnion$TypeAToJson(this);

}
@JsonSerializable(explicitToJson: true) class SomeQuery$SomeObject$SomeUnion$TypeB extends SomeQuery$SomeObject$SomeUnion with EquatableMixin {SomeQuery$SomeObject$SomeUnion$TypeB();

factory SomeQuery$SomeObject$SomeUnion$TypeB.fromJson(Map<String, dynamic> json) => _$SomeQuery$SomeObject$SomeUnion$TypeBFromJson(json);

int? b;

@JsonKey(name: '_') String? $;

@JsonKey(name: '_b') String? $b;

@JsonKey(name: '_b_b') String? $bB;

@JsonKey(name: '_b_b_') String? $bB_;

@JsonKey(name: 'new') String? kw$new;

@JsonKey(name: 'IN') String? kw$IN;

@JsonKey(name: '__typename') @override String? $$typename;

@override List<Object?> get props => [...super.props, b, $, $b, $bB, $bB_, kw$new, kw$IN, $$typename];

@override Map<String, dynamic> toJson() => _$SomeQuery$SomeObject$SomeUnion$TypeBToJson(this);

}
@JsonSerializable(explicitToJson: true) class SomeQuery$SomeObject$SomeUnion extends JsonSerializable with EquatableMixin {SomeQuery$SomeObject$SomeUnion();

factory SomeQuery$SomeObject$SomeUnion.fromJson(Map<String, dynamic> json) {switch (json['__typename'].toString()) {
      case r'TypeA':
        return SomeQuery$SomeObject$SomeUnion$TypeA.fromJson(json);
      case r'TypeB':
        return SomeQuery$SomeObject$SomeUnion$TypeB.fromJson(json);
      default:
    }
    return _$SomeQuery$SomeObject$SomeUnionFromJson(json);
}

@JsonKey(name: '__typename') String? $$typename;

@override List<Object?> get props => [$$typename];

@override Map<String, dynamic> toJson() {switch ($$typename) {
      case r'TypeA':
        return (this as SomeQuery$SomeObject$SomeUnion$TypeA).toJson();
      case r'TypeB':
        return (this as SomeQuery$SomeObject$SomeUnion$TypeB).toJson();
      default:
    }
    return _$SomeQuery$SomeObject$SomeUnionToJson(this);
}
}
@JsonSerializable(explicitToJson: true) class SomeQuery$SomeObject extends JsonSerializable with EquatableMixin {SomeQuery$SomeObject();

factory SomeQuery$SomeObject.fromJson(Map<String, dynamic> json) => _$SomeQuery$SomeObjectFromJson(json);

SomeQuery$SomeObject$SomeUnion? o;

@override List<Object?> get props => [o];

@override Map<String, dynamic> toJson() => _$SomeQuery$SomeObjectToJson(this);

}
''';
