import 'package:dartpollo_generator/generator/data/data.dart';
import 'package:test/test.dart';

import '../../helpers.dart';

void main() {
  group('Fragment duplication', () {
    test(
      'Fragment duplication should be properly handeled',
      () => testGenerator(
        namingScheme: 'pathedWithFields',
        query: queryString,
        schema: r'''
          schema {
            query: Query
          }

          type Query {
            pokemon(id: String, name: String): Pokemon
            allPokemons: [Pokemon]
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
        sourceAssetsMap: {
          'a|fragment.frag': fragmentsString,
          'a|queries/another_query.graphql': anotherQueryString,
        },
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
  query PokemonData {
      pokemon(name: "Pikachu") {
        ...Pokemon
      }
  }
''';

const anotherQueryString = '''
  query AllPokemonsData {
      allPokemons {
        ...Pokemon
      }
  }
''';

final LibraryDefinition libraryDefinition = LibraryDefinition(
  basename: r'**.graphql',
  queries: [
    QueryDefinition(
      name: QueryName(name: r'PokemonData$_Query'),
      operationName: r'PokemonData',
      classes: [
        ClassDefinition(
          name: ClassName(name: r'PokemonData$_Query$_pokemon'),
          mixins: [
            FragmentName(name: r'PokemonMixin'),
            FragmentName(name: r'PokemonPartsMixin'),
          ],
          typeNameField: const ClassPropertyName(name: r'__typename'),
        ),
        ClassDefinition(
          name: ClassName(name: r'PokemonData$_Query'),
          properties: [
            ClassProperty(
              type: TypeName(name: r'PokemonData$_Query$_pokemon'),
              name: const ClassPropertyName(name: r'pokemon'),
            ),
          ],
          typeNameField: const ClassPropertyName(name: r'__typename'),
        ),
        ClassDefinition(
          name: ClassName(name: r'PokemonMixin$_evolution'),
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
              type: TypeName(name: r'PokemonMixin$_evolution'),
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
    QueryDefinition(
      name: QueryName(name: r'AllPokemonsData$_Query'),
      operationName: r'AllPokemonsData',
      classes: [
        ClassDefinition(
          name: ClassName(name: r'AllPokemonsData$_Query$_allPokemons'),
          mixins: [
            FragmentName(name: r'PokemonMixin'),
            FragmentName(name: r'PokemonPartsMixin'),
          ],
          typeNameField: const ClassPropertyName(name: r'__typename'),
        ),
        ClassDefinition(
          name: ClassName(name: r'AllPokemonsData$_Query'),
          properties: [
            ClassProperty(
              type: ListOfTypeName(
                typeName: TypeName(
                  name: r'AllPokemonsData$_Query$_allPokemons',
                ),
                isNonNull: false,
              ),
              name: const ClassPropertyName(name: r'allPokemons'),
            ),
          ],
          typeNameField: const ClassPropertyName(name: r'__typename'),
        ),
        ClassDefinition(
          name: ClassName(name: r'PokemonMixin$_evolution'),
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
              type: TypeName(name: r'PokemonMixin$_evolution'),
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
PokemonMixin$Evolution? evolution;
}mixin PokemonNameMixin {
  String? name;
}mixin PokemonPartsMixin {
  String? number;
String? name;
}@JsonSerializable(explicitToJson: true) class AllPokemonsData$Query$AllPokemons extends JsonSerializable with EquatableMixin,PokemonMixin,PokemonPartsMixin {AllPokemonsData$Query$AllPokemons();

factory AllPokemonsData$Query$AllPokemons.fromJson(Map<String, dynamic> json) => _$AllPokemonsData$Query$AllPokemonsFromJson(json);

@override List<Object?> get props => [id, evolution, number, name];

@override Map<String, dynamic> toJson() => _$AllPokemonsData$Query$AllPokemonsToJson(this);

}
@JsonSerializable(explicitToJson: true) class AllPokemonsData$Query extends JsonSerializable with EquatableMixin {AllPokemonsData$Query();

factory AllPokemonsData$Query.fromJson(Map<String, dynamic> json) => _$AllPokemonsData$QueryFromJson(json);

List<AllPokemonsData$Query$AllPokemons?>? allPokemons;

@override List<Object?> get props => [allPokemons];

@override Map<String, dynamic> toJson() => _$AllPokemonsData$QueryToJson(this);

}
@JsonSerializable(explicitToJson: true) class PokemonMixin$Evolution extends JsonSerializable with EquatableMixin,PokemonNameMixin {PokemonMixin$Evolution();

factory PokemonMixin$Evolution.fromJson(Map<String, dynamic> json) => _$PokemonMixin$EvolutionFromJson(json);

@override List<Object?> get props => [name];

@override Map<String, dynamic> toJson() => _$PokemonMixin$EvolutionToJson(this);

}
@JsonSerializable(explicitToJson: true) class PokemonData$Query$Pokemon extends JsonSerializable with EquatableMixin,PokemonMixin,PokemonPartsMixin {PokemonData$Query$Pokemon();

factory PokemonData$Query$Pokemon.fromJson(Map<String, dynamic> json) => _$PokemonData$Query$PokemonFromJson(json);

@override List<Object?> get props => [id, evolution, number, name];

@override Map<String, dynamic> toJson() => _$PokemonData$Query$PokemonToJson(this);

}
@JsonSerializable(explicitToJson: true) class PokemonData$Query extends JsonSerializable with EquatableMixin {PokemonData$Query();

factory PokemonData$Query.fromJson(Map<String, dynamic> json) => _$PokemonData$QueryFromJson(json);

PokemonData$Query$Pokemon? pokemon;

@override List<Object?> get props => [pokemon];

@override Map<String, dynamic> toJson() => _$PokemonData$QueryToJson(this);

}
''';
