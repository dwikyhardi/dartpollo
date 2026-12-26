import 'package:dartpollo_annotation/schema/schema_options.dart';
import 'package:dartpollo_generator/services/schema_service.dart';
import 'package:gql/ast.dart';
import 'package:test/test.dart';

void main() {
  group('SchemaService', () {
    late DocumentNode basicSchema;
    late DocumentNode complexSchema;
    late GeneratorOptions basicOptions;
    late GeneratorOptions customScalarOptions;

    setUp(() {
      // Basic schema with simple types
      basicSchema = const DocumentNode(
        definitions: [
          ObjectTypeDefinitionNode(
            name: NameNode(value: 'User'),
            fields: [
              FieldDefinitionNode(
                name: NameNode(value: 'id'),
                type: NamedTypeNode(
                  name: NameNode(value: 'ID'),
                  isNonNull: true,
                ),
              ),
              FieldDefinitionNode(
                name: NameNode(value: 'name'),
                type: NamedTypeNode(
                  name: NameNode(value: 'String'),
                  isNonNull: true,
                ),
              ),
            ],
          ),
          ScalarTypeDefinitionNode(
            name: NameNode(value: 'DateTime'),
          ),
        ],
      );

      // Complex schema with various types
      complexSchema = const DocumentNode(
        definitions: [
          ObjectTypeDefinitionNode(
            name: NameNode(value: 'User'),
            fields: [
              FieldDefinitionNode(
                name: NameNode(value: 'id'),
                type: NamedTypeNode(
                  name: NameNode(value: 'ID'),
                  isNonNull: true,
                ),
              ),
              FieldDefinitionNode(
                name: NameNode(value: 'profile'),
                type: NamedTypeNode(
                  name: NameNode(value: 'Profile'),
                ),
              ),
              FieldDefinitionNode(
                name: NameNode(value: 'posts'),
                type: ListTypeNode(
                  type: NamedTypeNode(
                    name: NameNode(value: 'Post'),
                    isNonNull: true,
                  ),
                  isNonNull: true,
                ),
              ),
            ],
            interfaces: [NamedTypeNode(name: NameNode(value: 'Node'))],
          ),
          InterfaceTypeDefinitionNode(
            name: NameNode(value: 'Node'),
            fields: [
              FieldDefinitionNode(
                name: NameNode(value: 'id'),
                type: NamedTypeNode(
                  name: NameNode(value: 'ID'),
                  isNonNull: true,
                ),
              ),
            ],
          ),
          ObjectTypeDefinitionNode(
            name: NameNode(value: 'Profile'),
            fields: [
              FieldDefinitionNode(
                name: NameNode(value: 'bio'),
                type: NamedTypeNode(
                  name: NameNode(value: 'String'),
                ),
              ),
            ],
          ),
          ObjectTypeDefinitionNode(
            name: NameNode(value: 'Post'),
            fields: [
              FieldDefinitionNode(
                name: NameNode(value: 'title'),
                type: NamedTypeNode(
                  name: NameNode(value: 'String'),
                  isNonNull: true,
                ),
              ),
              FieldDefinitionNode(
                name: NameNode(value: 'status'),
                type: NamedTypeNode(
                  name: NameNode(value: 'PostStatus'),
                  isNonNull: true,
                ),
              ),
            ],
          ),
          EnumTypeDefinitionNode(
            name: NameNode(value: 'PostStatus'),
            values: [
              EnumValueDefinitionNode(
                name: NameNode(value: 'DRAFT'),
              ),
              EnumValueDefinitionNode(
                name: NameNode(value: 'PUBLISHED'),
              ),
            ],
          ),
          InputObjectTypeDefinitionNode(
            name: NameNode(value: 'CreateUserInput'),
            fields: [
              InputValueDefinitionNode(
                name: NameNode(value: 'name'),
                type: NamedTypeNode(
                  name: NameNode(value: 'String'),
                  isNonNull: true,
                ),
              ),
              InputValueDefinitionNode(
                name: NameNode(value: 'email'),
                type: NamedTypeNode(
                  name: NameNode(value: 'String'),
                  isNonNull: true,
                ),
              ),
            ],
          ),
          UnionTypeDefinitionNode(
            name: NameNode(value: 'SearchResult'),
            types: [
              NamedTypeNode(name: NameNode(value: 'User')),
              NamedTypeNode(name: NameNode(value: 'Post')),
            ],
          ),
          ScalarTypeDefinitionNode(
            name: NameNode(value: 'DateTime'),
          ),
          ScalarTypeDefinitionNode(
            name: NameNode(value: 'JSON'),
          ),
        ],
      );

      basicOptions = GeneratorOptions(
        scalarMapping: [],
      );

      customScalarOptions = GeneratorOptions(
        scalarMapping: [
          ScalarMap(
            graphQLType: 'DateTime',
            dartType: const DartType(
              name: 'DateTime',
              imports: ['dart:core'],
            ),
          ),
          ScalarMap(
            graphQLType: 'JSON',
            dartType: const DartType(
              name: 'Map<String, dynamic>',
              imports: ['dart:convert'],
            ),
            customParserImport: 'package:json_annotation/json_annotation.dart',
          ),
        ],
      );
    });

    group('constructor and initialization', () {
      test('should parse schema and populate type visitor', () {
        final service = SchemaService(basicSchema);

        // Check that types are populated
        expect(service.typeVisitor.types, isNotEmpty);
        expect(service.typeVisitor.types.containsKey('User'), isTrue);
        expect(service.typeVisitor.types.containsKey('DateTime'), isTrue);

        // Check default scalars are included
        expect(service.typeVisitor.types.containsKey('String'), isTrue);
        expect(service.typeVisitor.types.containsKey('ID'), isTrue);
        expect(service.typeVisitor.types.containsKey('Int'), isTrue);
        expect(service.typeVisitor.types.containsKey('Float'), isTrue);
        expect(service.typeVisitor.types.containsKey('Boolean'), isTrue);
      });

      test('should handle complex schema with all type kinds', () {
        final service = SchemaService(complexSchema);

        expect(service.typeVisitor.types.containsKey('User'), isTrue);
        expect(service.typeVisitor.types.containsKey('Node'), isTrue);
        expect(service.typeVisitor.types.containsKey('Profile'), isTrue);
        expect(service.typeVisitor.types.containsKey('Post'), isTrue);
        expect(service.typeVisitor.types.containsKey('PostStatus'), isTrue);
        expect(
          service.typeVisitor.types.containsKey('CreateUserInput'),
          isTrue,
        );
        expect(service.typeVisitor.types.containsKey('SearchResult'), isTrue);
        expect(service.typeVisitor.types.containsKey('DateTime'), isTrue);
        expect(service.typeVisitor.types.containsKey('JSON'), isTrue);
      });
    });

    group('extractCustomImports', () {
      test('should return empty list when no custom scalars', () {
        final service = SchemaService(basicSchema);

        final imports = service.extractCustomImports(basicOptions);
        expect(imports, isEmpty);
      });

      test('should extract imports from custom scalar mappings', () {
        final service = SchemaService(complexSchema);

        final imports = service.extractCustomImports(customScalarOptions);
        expect(imports, hasLength(3));
        expect(imports, contains('dart:core'));
        expect(imports, contains('dart:convert'));
        expect(
          imports,
          contains('package:json_annotation/json_annotation.dart'),
        );
      });

      test('should deduplicate imports', () {
        final optionsWithDuplicates = GeneratorOptions(
          scalarMapping: [
            ScalarMap(
              graphQLType: 'DateTime',
              dartType: const DartType(
                name: 'DateTime',
                imports: ['dart:core', 'dart:core'], // Duplicate import
              ),
            ),
            ScalarMap(
              graphQLType: 'JSON',
              dartType: const DartType(
                name: 'Map<String, dynamic>',
                imports: ['dart:core'], // Same import as above
              ),
            ),
          ],
        );

        final service = SchemaService(complexSchema);
        final imports = service.extractCustomImports(optionsWithDuplicates);

        // Should contain only one instance of 'dart:core'
        expect(imports.where((i) => i == 'dart:core').length, equals(1));
      });
    });

    group('error cases and edge conditions', () {
      test('should handle custom scalar options with null values', () {
        final optionsWithNulls = GeneratorOptions(
          scalarMapping: [
            ScalarMap(
              graphQLType: 'DateTime',
            ),
            ScalarMap(
              dartType: const DartType(name: 'String'),
            ),
          ],
        );

        final service = SchemaService(complexSchema);

        // Should not throw, but should handle null values gracefully
        expect(
          () => service.extractCustomImports(optionsWithNulls),
          returnsNormally,
        );
      });
    });
  });
}
