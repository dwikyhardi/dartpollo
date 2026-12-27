import 'package:code_builder/code_builder.dart';
import 'package:collection/collection.dart' show IterableExtension;
import 'package:dartpollo_generator/generator/data/data.dart';
import 'package:dartpollo_generator/generator/data/enum_value_definition.dart';
import 'package:dartpollo_generator/generator/errors.dart';
import 'package:gql/ast.dart';

// ignore: implementation_imports
import 'package:gql_code_builder/src/ast.dart' as dart;
import 'package:recase/recase.dart';

import 'helpers.dart';

/// Generates a [Spec] of a single enum definition.
Spec enumDefinitionToSpec(EnumDefinition definition) => CodeExpression(
  Code('''enum ${definition.name.namePrintable} {
  ${definition.values.removeDuplicatedBy((i) => i).map(_enumValueToSpec).join()}
}'''),
);

String _enumValueToSpec(EnumValueDefinition value) {
  final annotations = value.annotations
      .map((annotation) => '@$annotation')
      .followedBy(['@JsonValue(\'${value.name.name}\')'])
      .join(' ');

  return '$annotations${value.name.namePrintable}, ';
}

String _fromJsonBody(
  ClassDefinition definition,
  ClassPropertyName typeNameField,
) {
  final buffer = StringBuffer()
    ..writeln(
      '''switch (json['${typeNameField.name}'].toString()) {''',
    );

  _writeCases(buffer, definition, (name) => '$name.fromJson(json)');

  buffer.writeln('''      default:
    }
    return _\$${definition.name.namePrintable}FromJson(json);''');
  return buffer.toString();
}

String _toJsonBody(
  ClassDefinition definition,
  ClassPropertyName typeNameField,
) {
  final buffer = StringBuffer();
  final typeName = typeNameField.namePrintable;
  buffer.writeln('''switch ($typeName) {''');

  _writeCases(buffer, definition, (name) => '(this as $name).toJson()');

  buffer.writeln('''      default:
    }
    return _\$${definition.name.namePrintable}ToJson(this);''');
  return buffer.toString();
}

/// Writes the cases of [definition], with one body for the types that share a
/// class.
void _writeCases(
  StringBuffer buffer,
  ClassDefinition definition,
  String Function(String className) result,
) {
  final typesOf = <String, List<String>>{};
  definition.factoryPossibilities.forEach(
    (type, name) => (typesOf[name.namePrintable] ??= []).add(type),
  );
  typesOf.forEach((className, types) {
    for (final type in types) {
      buffer.writeln("      case r'$type':");
    }
    buffer.writeln('        return ${result(className)};');
  });
}

Method _propsMethod(Iterable<String> body) {
  return Method(
    (m) => m
      ..type = MethodType.getter
      ..returns = refer('List<Object?>')
      ..annotations.add(const CodeExpression(Code('override')))
      ..name = 'props'
      ..lambda = true
      ..body = Code('[${body.toSet().join(', ')}]'),
  );
}

/// Generates a [Spec] of a single class definition.
Spec classDefinitionToSpec(
  ClassDefinition definition,
  Iterable<FragmentClassDefinition> fragments,
  Iterable<ClassDefinition> classes,
) {
  final hasPossibilities = definition.factoryPossibilities.isNotEmpty;

  final properties = definition.mixins
      .expand(
        (i) => fragments
            .firstWhere(
              (f) => f.name == i,
              orElse: () => throw MissingFragmentException(
                i.namePrintable,
                definition.name.namePrintable,
              ),
            )
            .properties,
      )
      .followedBy(definition.properties)
      .toList();

  // The operation can select the type name under an alias only.
  final typeNames = properties.where((p) => p.isResolveType).map((p) => p.name);
  final typeNameField = typeNames.contains(definition.typeNameField)
      ? definition.typeNameField
      : typeNames.firstOrNull ?? definition.typeNameField;

  final fromJson = Constructor(
    (b) => b
      ..factory = true
      ..name = 'fromJson'
      ..lambda = !hasPossibilities
      ..requiredParameters.add(
        Parameter(
          (p) => p
            ..type = refer('Map<String, dynamic>')
            ..name = 'json',
        ),
      )
      ..body = Code(
        hasPossibilities
            ? _fromJsonBody(definition, typeNameField)
            : '_\$${definition.name.namePrintable}FromJson(json)',
      ),
  );

  final toJson = Method(
    (m) => m
      ..name = 'toJson'
      ..lambda = !hasPossibilities
      ..annotations.add(const CodeExpression(Code('override')))
      ..returns = refer('Map<String, dynamic>')
      ..body = Code(
        hasPossibilities
            ? _toJsonBody(definition, typeNameField)
            : '_\$${definition.name.namePrintable}ToJson(this)',
      ),
  );

  final extendedClass = classes.firstWhereOrNull(
    (e) => e.name == definition.extension,
  );

  return Class(
    (b) => b
      ..annotations.add(
        const CodeExpression(Code('JsonSerializable(explicitToJson: true)')),
      )
      ..name = definition.name.namePrintable
      ..mixins.addAll([
        refer('EquatableMixin'),
        ...definition.mixins.map((i) => refer(i.namePrintable)),
      ])
      ..methods.addAll([
        _propsMethod([
          if (definition.extension != null) '...super.props',
          ...properties.map((p) => p.name.namePrintable),
        ]),
      ])
      ..extend = definition.extension != null
          ? refer(definition.extension!.namePrintable)
          : refer('JsonSerializable')
      ..constructors.add(
        Constructor((b) {
          if (definition.isInput) {
            b.optionalParameters.addAll(
              definition.properties.map(
                (property) => Parameter((p) {
                  p
                    ..name = property.name.namePrintable
                    ..named = true
                    ..toThis = true
                    ..required = property.type.isNonNull;
                }),
              ),
            );
          }
        }),
      )
      ..constructors.add(fromJson)
      ..methods.add(toJson)
      ..fields.addAll(
        definition.properties.map((p) {
          if (extendedClass != null &&
              extendedClass.properties.any((e) => e == p)) {
            p.annotations.add('override');
          }

          final field = Field((f) {
            f
              ..name = p.name.namePrintable
              ..late = p.type.isNonNull
              ..type = refer(p.type.namePrintable)
              ..annotations.addAll(
                p.annotations.map((e) => CodeExpression(Code(e))),
              );
          });
          return field;
        }),
      ),
  );
}

/// Generates a [Spec] of a single fragment class definition.
Spec fragmentClassDefinitionToSpec(FragmentClassDefinition definition) {
  final fields = definition.properties.map((p) {
    final lines = <String>[
      ...p.annotations.map((e) => '@$e'),
      '${p.type.isNonNull ? 'late ' : ''}${p.type.namePrintable} ${p.name.namePrintable};',
    ];
    return lines.join('\n');
  });

  return CodeExpression(
    Code('''mixin ${definition.name.namePrintable} {
  ${fields.join('\n')}
}'''),
  );
}

/// The name of the arguments class of each query in [queries]. Operations of
/// different types can have the same name. Then only one of them has the plain
/// name, and the others have their type in it, as in `FooMutationArguments`.
Map<QueryDefinition, String> _argumentsNames(
  Iterable<QueryDefinition> queries,
) {
  const order = ['Query', 'Mutation', 'Subscription'];
  final owners = <String?, String>{};
  for (final query in queries.where((q) => q.inputs.isNotEmpty)) {
    final owner = owners[query.className];
    if (owner == null || order.indexOf(query.suffix) < order.indexOf(owner)) {
      owners[query.className] = query.suffix;
    }
  }
  return Map.identity()..addAll({
    for (final query in queries)
      query: owners[query.className] == query.suffix
          ? '${query.className}Arguments'
          : '${query.className}${query.suffix}Arguments',
  });
}

/// Generates a [Spec] of a mutation argument class.
Spec generateArgumentClassSpec(QueryDefinition definition, {String? name}) {
  final className = name ?? '${definition.className}Arguments';
  final fromJsonCtor = Constructor(
    (b) => b
      ..factory = true
      ..name = 'fromJson'
      ..lambda = true
      ..requiredParameters.add(
        Parameter(
          (p) => p
            ..type = refer('Map<String, dynamic>')
            ..name = 'json',
        ),
      )
      ..body = Code('_\$${className}FromJson(json)'),
  );

  final classBuilder = ClassBuilder()
    ..annotations.add(
      const CodeExpression(Code('JsonSerializable(explicitToJson: true)')),
    )
    ..name = className
    ..extend = refer('JsonSerializable')
    ..constructors.add(
      Constructor(
        (b) => b
          ..optionalParameters.addAll(
            definition.inputs.map(
              (input) => Parameter(
                (p) => p
                  ..name = input.name.namePrintable
                  ..named = true
                  ..toThis = true
                  ..required = input.type.isNonNull,
              ),
            ),
          ),
      ),
    )
    ..constructors.add(fromJsonCtor)
    ..fields.addAll(
      definition.inputs.map(
        (p) => Field((f) {
          f
            ..name = p.name.namePrintable
            ..late = p.type.isNonNull
            ..type = refer(p.type.namePrintable)
            ..annotations.addAll(
              p.annotations.map((e) => CodeExpression(Code(e))),
            );

          if (!p.type.isNonNull) {
            f.modifier = FieldModifier.final$;
          }
        }),
      ),
    )
    ..mixins.add(refer('EquatableMixin'))
    ..methods.add(
      _propsMethod(definition.inputs.map((input) => input.name.namePrintable)),
    )
    ..methods.add(
      Method(
        (m) => m
          ..name = 'toJson'
          ..lambda = true
          ..returns = refer('Map<String, dynamic>')
          ..annotations.add(const CodeExpression(Code('override')))
          ..body = Code('_\$${className}ToJson(this)'),
      ),
    );

  return classBuilder.build();
}

/// Text nodes that gql prints as the same text, written as Dart by
/// `gql_code_builder`, which uses `literalString`.
class _EscapeStrings extends TransformingVisitor {
  @override
  StringValueNode visitStringValueNode(StringValueNode node) => StringValueNode(
    value: escapeBeyondQuotes(graphqlStringContent(node.value)),
    // A block string would be printed with new indentation, which changes it.
    isBlock: false,
  );
}

Spec generateQuerySpec(QueryDefinition definition) {
  return Block(
    (b) => b
      ..statements.addAll([
        Code(
          "final ${definition.documentOperationName.constantCase} = '${definition.operationName}';",
        ),
        Code('final ${definition.documentName.constantCase} = '),
        dart.fromNode(transform(definition.document, [_EscapeStrings()])).code,
        const Code(';'),
      ]),
  );
}

/// Generates a [Spec] of a query/mutation class.
Spec generateQueryClassSpec(
  QueryDefinition definition, {
  String? argumentsName,
}) {
  final argumentsClass = argumentsName ?? '${definition.className}Arguments';
  final typeDeclaration = definition.inputs.isEmpty
      ? '${definition.name.namePrintable}, JsonSerializable'
      : '${definition.name.namePrintable}, $argumentsClass';

  final name = '${definition.className}${definition.suffix}';

  final constructor = definition.inputs.isEmpty
      ? Constructor()
      : Constructor(
          (b) => b
            ..optionalParameters.add(
              Parameter(
                (p) => p
                  ..name = 'variables'
                  ..toThis = true
                  ..named = true
                  ..required = true,
              ),
            ),
        );

  final fields = [
    Field(
      (f) => f
        ..annotations.add(const CodeExpression(Code('override')))
        ..modifier = FieldModifier.final$
        ..type = refer('DocumentNode', 'package:gql/ast.dart')
        ..name = 'document'
        ..assignment = Code(definition.documentName.constantCase),
    ),
    Field(
      (f) => f
        ..annotations.add(const CodeExpression(Code('override')))
        ..modifier = FieldModifier.final$
        ..type = refer('String')
        ..name = 'operationName'
        ..assignment = Code(definition.documentOperationName.constantCase),
    ),
  ];

  if (definition.inputs.isNotEmpty) {
    fields.add(
      Field(
        (f) => f
          ..annotations.add(const CodeExpression(Code('override')))
          ..modifier = FieldModifier.final$
          ..type = refer(argumentsClass)
          ..name = 'variables',
      ),
    );
  }

  return Class(
    (b) => b
      ..name = name
      ..extend = refer('GraphQLQuery<$typeDeclaration>')
      ..constructors.add(constructor)
      ..fields.addAll(fields)
      ..methods.add(
        _propsMethod([
          'document',
          'operationName${definition.inputs.isNotEmpty ? ', variables' : ''}',
        ]),
      )
      ..methods.add(
        Method(
          (m) => m
            ..annotations.add(const CodeExpression(Code('override')))
            ..returns = refer(definition.name.namePrintable)
            ..name = 'parse'
            ..requiredParameters.add(
              Parameter(
                (p) => p
                  ..type = refer('Map<String, dynamic>')
                  ..name = 'json',
              ),
            )
            ..lambda = true
            ..body = Code('${definition.name.namePrintable}.fromJson(json)'),
        ),
      ),
  );
}

/// Gathers and generates a [Spec] of a whole query/mutation and its
/// dependencies into a single library file.
Spec generateLibrarySpec(LibraryDefinition definition) {
  final importDirectives = [
    Directive.import('package:json_annotation/json_annotation.dart'),
    Directive.import('package:gql/ast.dart'),
    Directive.import('package:equatable/equatable.dart'),
  ];

  if (definition.queries.any((q) => q.generateHelpers)) {
    importDirectives.insertAll(0, [
      Directive.import('package:dartpollo/dartpollo.dart'),
    ]);
  }

  importDirectives.addAll(definition.customImports.map(Directive.import));

  final bodyDirectives = <Spec>[
    CodeExpression(Code('part \'${definition.basename}.g.dart\';')),
  ];

  final uniqueDefinitions = {
    for (final query in definition.queries)
      for (final element in query.classes) element.name.name: element,
  }.values;

  final fragments = uniqueDefinitions.whereType<FragmentClassDefinition>();
  final classes = uniqueDefinitions.whereType<ClassDefinition>();
  final enums = uniqueDefinitions.whereType<EnumDefinition>();

  bodyDirectives
    ..addAll(fragments.map(fragmentClassDefinitionToSpec))
    ..addAll(
      classes.map((cDef) => classDefinitionToSpec(cDef, fragments, classes)),
    )
    ..addAll(enums.map(enumDefinitionToSpec));

  final argumentsNames = _argumentsNames(definition.queries);
  for (final queryDef in definition.queries) {
    if (queryDef.generateHelpers || queryDef.generateQueries) {
      if (queryDef.inputs.isNotEmpty) {
        bodyDirectives.add(
          generateArgumentClassSpec(queryDef, name: argumentsNames[queryDef]),
        );
      }

      bodyDirectives.add(generateQuerySpec(queryDef));
    }

    if (queryDef.generateHelpers) {
      bodyDirectives.add(
        generateQueryClassSpec(
          queryDef,
          argumentsName: argumentsNames[queryDef],
        ),
      );
    }
  }

  return Library(
    (b) => b
      ..directives.addAll(importDirectives)
      ..body.addAll(bodyDirectives),
  );
}

/// Emit a [Spec] into a String, considering Dart formatting.
String specToString(Spec spec) {
  final emitter = DartEmitter(useNullSafetySyntax: true, orderDirectives: true);
  return spec.accept(emitter).toString();
}

/// Generate Dart code typings from a query or mutation and its response from
/// a [QueryDefinition] into a buffer.
///
/// The output is intentionally emitted as-is (no `dart_style` post-processing)
/// so that the generated file looks like a plain, freezed-style generated
/// artifact. Consumers should rely on the header comments below to skip lints
/// and coverage for the file rather than on a specific whitespace layout.
void writeLibraryDefinitionToBuffer(
  StringBuffer buffer,
  List<String> ignoreForFile,
  LibraryDefinition definition,
) {
  buffer
    ..writeln('// GENERATED CODE - DO NOT MODIFY BY HAND')
    ..writeln('// coverage:ignore-file')
    ..writeln('// ignore_for_file: type=lint')
    ..writeln('// ignore_for_file: $_defaultIgnoreForFile');
  if (ignoreForFile.isNotEmpty) {
    buffer.writeln(
      '// ignore_for_file: ${Set<String>.from(ignoreForFile).join(', ')}',
    );
  }
  buffer
    ..write('\n')
    ..writeln('// dart format off')
    ..write(specToString(generateLibrarySpec(definition)));
}

/// The default set of analyzer/lint rules ignored in every generated file.
///
/// Mirrors what freezed-generated files emit, so the produced code does not
/// surface lints or skew coverage reports for consumers.
const String _defaultIgnoreForFile =
    'unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark';
