import 'package:dartpollo_generator/generator/data/definition.dart';
import 'package:dartpollo_generator/generator/data_printer.dart';
import 'package:dartpollo_generator/generator/helpers.dart';
import 'package:recase/recase.dart';

/// Define a property (field) from a class.
class ClassProperty extends Definition with DataPrinter {
  /// Instantiate a property (field) from a class.
  ClassProperty({
    required this.name,
    required this.type,
    this.annotations = const [],
    this.isResolveType = false,
  }) : assert(hasValue(type) && hasValue(name)),
       super(name: name);
  @override
  final ClassPropertyName name;

  /// The property type.
  final TypeName type;

  /// Some other custom annotation.
  final List<String> annotations;

  /// Whether this parameter corresponds to the __resolveType (or equivalent)
  final bool isResolveType;

  /// If property is an override from super class.
  bool get isOverride => annotations.contains('override');

  /// Creates a copy of [ClassProperty] without modifying the original.
  ClassProperty copyWith({
    TypeName? type,
    ClassPropertyName? name,
    List<String>? annotations,
    bool? isResolveType,
  }) => ClassProperty(
    type: type ?? this.type,
    name: name ?? this.name,
    annotations: annotations ?? this.annotations,
    isResolveType: isResolveType ?? this.isResolveType,
  );

  @override
  Map<String, Object> get namedProps => {
    'type': type,
    'name': name,
    'annotations': annotations,
    'isResolveType': isResolveType,
  };
}

/// Class property name
class ClassPropertyName extends Name with DataPrinter {
  /// Instantiate a class property name definition.
  const ClassPropertyName({required super.name});

  @override
  String normalize(String name) {
    final normalized = super.normalize(name);
    final suffix = RegExp(r'_*$').stringMatch(normalized)!;
    return escapeClassMember(ReCase(normalized).camelCase + suffix);
  }

  @override
  Map<String, Object?> get namedProps => {
    'name': name,
  };
}

const _camelCaseTypes = {'bool', 'double', 'int'};

/// Type name
class TypeName extends Name with DataPrinter {
  /// Instantiate a type name definition.
  TypeName({
    required super.name,
    this.isNonNull = false,
  });

  /// If this type is non-null
  final bool isNonNull;

  @override
  Map<String, Object?> get namedProps => {
    'name': name,
    if (isNonNull) 'isNonNull': true,
  };

  @override
  String get namePrintable => escapeTypeName(super.namePrintable);

  @override
  List<Object?> get props => [name, isNonNull];

  @override
  String normalize(String name) {
    final normalized = super.normalize(name);
    if (_camelCaseTypes.contains(normalized)) {
      return '$normalized${isNonNull ? '' : '?'}';
    }

    return '${ReCase(normalized).pascalCase}${isNonNull ? '' : '?'}';
  }
}

/// Type name
class DartTypeName extends TypeName with DataPrinter {
  /// Instantiate a type name definition.
  DartTypeName({
    required super.name,
    super.isNonNull,
  });

  // A Dart type can be `Function` itself.
  @override
  String get namePrintable => normalize(name);

  @override
  String normalize(String name) => '$name${isNonNull ? '' : '?'}';
}

/// Type name
class ListOfTypeName extends TypeName with DataPrinter {
  /// Instantiate a type name definition.
  ListOfTypeName({
    required this.typeName,
    super.isNonNull = true,
  }) : super(name: typeName.name);

  /// Internal type name
  final TypeName typeName;

  @override
  Map<String, Object> get namedProps => {
    'typeName': typeName,
    'isNonNull': isNonNull,
  };

  @override
  String normalize(String? name) =>
      'List<${typeName.namePrintable}>${isNonNull ? '' : '?'}';
}
