import 'package:json_annotation/json_annotation.dart';
import 'package:yaml/yaml.dart';

part 'schema_options.g.dart';

/// This generator options, gathered from `build.yaml` file.
@JsonSerializable(
  fieldRename: FieldRename.snake,
  anyMap: true,
  createToJson: false,
)
class GeneratorOptions {
  /// Instantiate generator options.
  GeneratorOptions({
    this.generateHelpers = true,
    this.generateQueries = true,
    this.scalarMapping = const [],
    this.fragmentsGlob,
    this.convertEnumToString = false,
    this.optimizeDocumentNodes = false,
    this.schemaMapping = const [],
    this.ignoreForFile = const [],
  });

  /// Build options from a JSON map.
  factory GeneratorOptions.fromJson(Map<String, dynamic> json) =>
      _$GeneratorOptionsFromJson(json);

  /// If instances of GraphQLQuery should be generated.
  @JsonKey(defaultValue: true)
  final bool generateHelpers;

  /// If query documents and operation names should be generated
  @JsonKey(defaultValue: true)
  final bool generateQueries;

  /// A list of scalar mappings.
  @JsonKey(defaultValue: [])
  final List<ScalarMap?> scalarMapping;

  /// A list of fragments apply for all query files without declare them.
  final String? fragmentsGlob;

  /// A list of schema mappings.
  @JsonKey(defaultValue: [])
  final List<SchemaMap> schemaMapping;

  /// A list of linter rules to ignore
  /// in generated files.
  @JsonKey(defaultValue: [])
  final List<String> ignoreForFile;

  @JsonKey(defaultValue: false)
  final bool convertEnumToString;

  /// If DocumentNode generation should be optimized using template-based helpers.
  /// This reduces DocumentNode verbosity by 40-50% through intelligent caching
  /// and simplified helper functions.
  @JsonKey(defaultValue: false, name: 'optimize_document_nodes')
  final bool optimizeDocumentNodes;

  /// Creates a copy of this [GeneratorOptions] but with the given fields
  /// replaced with the new values.
  GeneratorOptions copyWith({
    List<SchemaMap>? schemaMapping,
  }) {
    return GeneratorOptions(
      generateHelpers: generateHelpers,
      generateQueries: generateQueries,
      scalarMapping: scalarMapping,
      fragmentsGlob: fragmentsGlob,
      schemaMapping: schemaMapping ?? this.schemaMapping,
      ignoreForFile: ignoreForFile,
      convertEnumToString: convertEnumToString,
      optimizeDocumentNodes: optimizeDocumentNodes,
    );
  }
}

/// Define a Dart type.
@JsonSerializable(createToJson: false)
class DartType {
  /// Instantiate a Dart type.
  const DartType({
    this.name,
    this.imports = const [],
  });

  /// Build a Dart type from a JSON string or map.
  factory DartType.fromJson(dynamic json) {
    if (json is String) {
      return DartType(name: json);
    } else if (json is Map<String, dynamic>) {
      return _$DartTypeFromJson(json);
    } else if (json is YamlMap) {
      return _$DartTypeFromJson({
        'name': json['name'],
        'imports': json['imports'],
      });
    } else {
      throw FormatException('Invalid YAML: $json');
    }
  }

  /// Dart type name.
  final String? name;

  /// Package imports related to this type.
  @JsonKey(defaultValue: <String>[])
  final List<String> imports;
}

/// Maps a GraphQL scalar to a Dart type.
@JsonSerializable(fieldRename: FieldRename.snake, createToJson: false)
class ScalarMap {
  /// Instatiates a scalar mapping.
  ScalarMap({
    this.graphQLType,
    this.dartType,
    this.customParserImport,
  });

  /// Build a scalar mapping from a JSON map.
  factory ScalarMap.fromJson(Map<String, dynamic> json) =>
      _$ScalarMapFromJson(json);

  /// The GraphQL type name.
  @JsonKey(name: 'graphql_type')
  final String? graphQLType;

  /// The Dart type linked to this GraphQL type.
  final DartType? dartType;

  /// If custom parser would be used.
  final String? customParserImport;
}

/// The naming scheme to be used on generated classes names.
enum NamingScheme {
  /// Default, where the names of previous types are used as prefix of the
  /// next class. This can generate duplication on certain schemas.
  pathedWithTypes,

  /// The names of previous fields are used as prefix of the next class.
  pathedWithFields,

  /// Considers only the actual GraphQL class name. This will probably lead to
  /// duplication and an Dartpollo error unless user uses aliases.
  simple,
}

/// Maps a GraphQL schema to queries files.
/// Output files are automatically generated in __generated__ directories
/// based on the queries_glob pattern and detected operation type.
@JsonSerializable(fieldRename: FieldRename.snake, createToJson: false)
class SchemaMap {
  /// Instantiates a schema mapping.
  SchemaMap({
    this.schema,
    this.queriesGlob,
    this.fragmentsGlob,
    this.typeNameField = '__typename',
    this.appendTypeName = false,
    this.convertEnumToString = false,
    this.namingScheme = NamingScheme.pathedWithTypes,
  });

  /// Build a schema mapping from a JSON map.
  factory SchemaMap.fromJson(Map<String, dynamic> json) =>
      _$SchemaMapFromJson(json);

  /// The GraphQL schema string.
  final String? schema;

  /// A glob to find queries files.
  final String? queriesGlob;

  /// A glob to find your fragments files.
  final String? fragmentsGlob;

  /// The resolve type field used on this schema.
  @JsonKey(defaultValue: '__typename')
  final String typeNameField;

  /// The resolve type field used on this schema.
  @JsonKey(defaultValue: false)
  final bool appendTypeName;

  @JsonKey(defaultValue: false)
  final bool convertEnumToString;

  /// The naming scheme to be used.
  ///
  /// - [NamingScheme.pathedWithTypes]: default, where the names of
  /// previous classes are used to generate the prefix.
  /// - [NamingScheme.pathedWithFields]: the field names are joined
  /// together to generate the path.
  /// - [NamingScheme.simple]: considers only the actual GraphQL class name.
  /// This will probably lead to duplication and an Dartpollo error unless you
  /// use aliases.
  @JsonKey(unknownEnumValue: NamingScheme.pathedWithTypes)
  final NamingScheme? namingScheme;

  SchemaMap copyWith({
    bool? convertEnumToString,
  }) {
    return SchemaMap(
      schema: schema,
      queriesGlob: queriesGlob,
      fragmentsGlob: fragmentsGlob,
      typeNameField: typeNameField,
      appendTypeName: appendTypeName,
      convertEnumToString: convertEnumToString ?? this.convertEnumToString,
      namingScheme: namingScheme,
    );
  }
}
