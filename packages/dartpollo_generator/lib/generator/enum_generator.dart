import 'package:dartpollo_generator/generator/data/data.dart';
import 'package:dartpollo_generator/generator/data/enum_value_definition.dart';
import 'package:dartpollo_generator/generator/data/nullable.dart';
import 'package:dartpollo_generator/generator/ephemeral_data.dart';
import 'package:dartpollo_generator/generator/helpers.dart';
import 'package:gql/ast.dart';

/// Generator for GraphQL enum types.
///
/// This class provides static methods for generating Dart enum definitions
/// from GraphQL enum type definitions. It handles:
/// - Enum value generation with proper naming conventions
/// - Unknown enum value handling for forward compatibility
/// - Enum-to-string conversion support
/// - Deprecated enum value handling
///
/// The generator follows GraphQL best practices by automatically adding
/// an UNKNOWN enum value to handle cases where the server returns enum
/// values not known to the client (useful for schema evolution).
class EnumGenerator {
  /// Private constructor to prevent instantiation.
  const EnumGenerator._();

  /// Standard enum value for handling unknown enum values from the server.
  ///
  /// This value is automatically added to all generated enums to provide
  /// forward compatibility when the GraphQL schema evolves and new enum
  /// values are added on the server side. The client can gracefully handle
  /// these unknown values instead of failing to deserialize.
  static final EnumValueDefinition unknownEnumValue = EnumValueDefinition(
    name: EnumValueName(name: 'UNKNOWN'),
  );

  /// Generates a complete enum definition from a GraphQL enum type definition.
  static EnumDefinition generateEnum(
    EnumTypeDefinitionNode node,
    Context context,
  ) {
    final enumName = EnumName(name: node.name.value);

    final nextContext = context.sameTypeWithNoPath(
      alias: enumName,
      ofUnion: Nullable<TypeDefinitionNode?>(null),
    );

    logFn(context, nextContext.align, '-> Enum');
    logFn(
      context,
      nextContext.align,
      '<- Generated enum ${enumName.namePrintable}.',
    );

    return EnumDefinition(
      name: enumName,
      values: generateEnumValues(node.values, context),
    );
  }

  /// Generate enum value definitions from GraphQL enum value definition nodes
  static List<EnumValueDefinition> generateEnumValues(
    List<EnumValueDefinitionNode> values,
    Context context,
  ) {
    final enumValues =
        values
            .map(
              (ev) => EnumValueDefinition(
                name: EnumValueName(name: ev.name.value),
                annotations: proceedDeprecated(ev.directives),
              ),
            )
            .toList()
          // Add the unknown enum value for handling unmapped values
          ..add(unknownEnumValue);

    return enumValues;
  }

  /// Handle enum-to-string conversion logic for class properties
  static ClassProperty handleEnumToStringConversion({
    required TypeNode fieldType,
    required TypeName dartTypeName,
    required ClassPropertyName name,
    required Map<String, String> jsonKeyAnnotation,
    List<DirectiveNode>? fieldDirectives,
  }) => ClassProperty(
    type: stringType(dartTypeName),
    name: name,
    annotations: [
      if (name.namePrintable != name.name) "JsonKey(name: '${name.name}')",
      ...proceedDeprecated(fieldDirectives),
    ],
  );

  /// The enum type [type], or a list of it, with `String` instead of the enum.
  static TypeName stringType(TypeName type) => switch (type) {
    // The items of a plain list are nullable, also when the schema says that
    // they are not. Code that uses the generated classes relies on this type.
    ListOfTypeName(:final typeName) when typeName is! ListOfTypeName =>
      ListOfTypeName(
        typeName: TypeName(name: 'String'),
        isNonNull: type.isNonNull,
      ),
    _ => _replaceLeaf(type),
  };

  static TypeName _replaceLeaf(TypeName type) => type is ListOfTypeName
      ? ListOfTypeName(
          typeName: _replaceLeaf(type.typeName),
          isNonNull: type.isNonNull,
        )
      : TypeName(name: 'String', isNonNull: type.isNonNull);

  /// Add unknown enum value annotation for regular enum handling
  static void addUnknownEnumValueAnnotation({
    required TypeNode fieldType,
    required TypeName dartTypeName,
    required Map<String, String> jsonKeyAnnotation,
  }) {
    var enumType = dartTypeName;
    while (enumType is ListOfTypeName) {
      enumType = enumType.typeName;
    }
    jsonKeyAnnotation['unknownEnumValue'] =
        '${enumType.dartTypeSafe}.${unknownEnumValue.name.namePrintable}';
  }
}
