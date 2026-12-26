// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'schema_options.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

GeneratorOptions _$GeneratorOptionsFromJson(Map json) => GeneratorOptions(
  generateHelpers: json['generate_helpers'] as bool? ?? true,
  generateQueries: json['generate_queries'] as bool? ?? true,
  scalarMapping:
      (json['scalar_mapping'] as List<dynamic>?)
          ?.map(
            (e) => e == null
                ? null
                : ScalarMap.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList() ??
      [],
  fragmentsGlob: json['fragments_glob'] as String?,
  convertEnumToString: json['convert_enum_to_string'] as bool? ?? false,
  optimizeDocumentNodes: json['optimize_document_nodes'] as bool? ?? false,
  schemaMapping:
      (json['schema_mapping'] as List<dynamic>?)
          ?.map((e) => SchemaMap.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList() ??
      [],
  ignoreForFile:
      (json['ignore_for_file'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      [],
);

DartType _$DartTypeFromJson(Map<String, dynamic> json) => DartType(
  name: json['name'] as String?,
  imports:
      (json['imports'] as List<dynamic>?)?.map((e) => e as String).toList() ??
      [],
);

ScalarMap _$ScalarMapFromJson(Map<String, dynamic> json) => ScalarMap(
  graphQLType: json['graphql_type'] as String?,
  dartType: json['dart_type'] == null
      ? null
      : DartType.fromJson(json['dart_type']),
  customParserImport: json['custom_parser_import'] as String?,
);

SchemaMap _$SchemaMapFromJson(Map<String, dynamic> json) => SchemaMap(
  schema: json['schema'] as String?,
  queriesGlob: json['queries_glob'] as String?,
  fragmentsGlob: json['fragments_glob'] as String?,
  typeNameField: json['type_name_field'] as String? ?? '__typename',
  appendTypeName: json['append_type_name'] as bool? ?? false,
  convertEnumToString: json['convert_enum_to_string'] as bool? ?? false,
  namingScheme:
      $enumDecodeNullable(
        _$NamingSchemeEnumMap,
        json['naming_scheme'],
        unknownValue: NamingScheme.pathedWithTypes,
      ) ??
      NamingScheme.pathedWithTypes,
);

const _$NamingSchemeEnumMap = {
  NamingScheme.pathedWithTypes: 'pathedWithTypes',
  NamingScheme.pathedWithFields: 'pathedWithFields',
  NamingScheme.simple: 'simple',
};
