import 'package:dartpollo_generator/generator/data/data.dart';
import 'package:test/test.dart';

import '../../helpers.dart';

void main() {
  group('On fragment spreads on other fragments', () {
    test(
      'Properties will be merged',
      () => testGenerator(
        query: queryString,
        schema: r'''
          schema {
            query: Query
          }

          type Query {
            pokemon(id: String, name: String): Pokemon
          }

          type Pokemon {
            id: String!
            name: String
            number: String
            evolution: Pokemon
          }
        ''',
        libraryDefinition: libraryDefinition,
        generatedFile: generatedFile,
        builderOptionsMap: {'fragments_glob': '**.frag'},
        sourceAssetsMap: {'a|fragment.frag': fragmentsString},
      ),
    );
  });
}

const fragmentsString = '''
  fragment PokemonParts on Pokemon {
    number
    name
  }
  
  fragment PokemonName on Pokemon {
    name
  }
  
  fragment Pokemon on Pokemon {
    id
    ...PokemonParts
    evolution {
      ...PokemonName
    }
  }
''';

const queryString = '''
  {
      pokemon(name: "Pikachu") {
        ...Pokemon
      }
  }
''';

final LibraryDefinition libraryDefinition = LibraryDefinition(
  basename: r'**.graphql',
  queries: [
    QueryDefinition(
      name: QueryName(name: r'Query$_Query'),
      operationName: r'query',
      classes: [
        ClassDefinition(
          name: ClassName(name: r'Query$_Query$_Pokemon'),
          mixins: [
            FragmentName(name: r'PokemonMixin'),
            FragmentName(name: r'PokemonPartsMixin'),
          ],
          typeNameField: const ClassPropertyName(name: r'__typename'),
        ),
        ClassDefinition(
          name: ClassName(name: r'Query$_Query'),
          properties: [
            ClassProperty(
              type: TypeName(name: r'Query$_Query$_Pokemon'),
              name: const ClassPropertyName(name: r'pokemon'),
            ),
          ],
          typeNameField: const ClassPropertyName(name: r'__typename'),
        ),
        ClassDefinition(
          name: ClassName(name: r'PokemonMixin$_Pokemon'),
          mixins: [FragmentName(name: r'PokemonNameMixin')],
          typeNameField: const ClassPropertyName(name: r'__typename'),
        ),
        FragmentClassDefinition(
          name: FragmentName(name: r'PokemonMixin'),
          properties: [
            ClassProperty(
              type: DartTypeName(name: r'String', isNonNull: true),
              name: const ClassPropertyName(name: r'id'),
            ),
            ClassProperty(
              type: TypeName(name: r'PokemonMixin$_Pokemon'),
              name: const ClassPropertyName(name: r'evolution'),
            ),
          ],
        ),
        FragmentClassDefinition(
          name: FragmentName(name: r'PokemonNameMixin'),
          properties: [
            ClassProperty(
              type: DartTypeName(name: r'String'),
              name: const ClassPropertyName(name: r'name'),
            ),
          ],
        ),
        FragmentClassDefinition(
          name: FragmentName(name: r'PokemonPartsMixin'),
          properties: [
            ClassProperty(
              type: DartTypeName(name: r'String'),
              name: const ClassPropertyName(name: r'number'),
            ),
            ClassProperty(
              type: DartTypeName(name: r'String'),
              name: const ClassPropertyName(name: r'name'),
            ),
          ],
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
import 'package:equatable/equatable.dart';import 'package:gql/ast.dart';import 'package:json_annotation/json_annotation.dart';part '**.graphql.g.dart';mixin PokemonMixin {
  late String id;
PokemonMixin$Pokemon? evolution;
}mixin PokemonNameMixin {
  String? name;
}mixin PokemonPartsMixin {
  String? number;
String? name;
}@JsonSerializable(explicitToJson: true) class Query$Query$Pokemon extends JsonSerializable with EquatableMixin,PokemonMixin,PokemonPartsMixin {Query$Query$Pokemon();

factory Query$Query$Pokemon.fromJson(Map<String, dynamic> json) => _$Query$Query$PokemonFromJson(json);

@override List<Object?> get props => [id, evolution, number, name];

@override Map<String, dynamic> toJson() => _$Query$Query$PokemonToJson(this);

}
@JsonSerializable(explicitToJson: true) class Query$Query extends JsonSerializable with EquatableMixin {Query$Query();

factory Query$Query.fromJson(Map<String, dynamic> json) => _$Query$QueryFromJson(json);

Query$Query$Pokemon? pokemon;

@override List<Object?> get props => [pokemon];

@override Map<String, dynamic> toJson() => _$Query$QueryToJson(this);

}
@JsonSerializable(explicitToJson: true) class PokemonMixin$Pokemon extends JsonSerializable with EquatableMixin,PokemonNameMixin {PokemonMixin$Pokemon();

factory PokemonMixin$Pokemon.fromJson(Map<String, dynamic> json) => _$PokemonMixin$PokemonFromJson(json);

@override List<Object?> get props => [name];

@override Map<String, dynamic> toJson() => _$PokemonMixin$PokemonToJson(this);

}
''';
