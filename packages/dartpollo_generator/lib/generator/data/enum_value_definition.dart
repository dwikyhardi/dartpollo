import 'package:dartpollo_generator/generator/data/definition.dart';
import 'package:dartpollo_generator/generator/data_printer.dart';
import 'package:dartpollo_generator/generator/helpers.dart';
import 'package:recase/recase.dart';

/// Enum value
class EnumValueDefinition extends Definition with DataPrinter {
  /// Instantiate an enum value
  EnumValueDefinition({
    required this.name,
    this.annotations = const [],
  }) : super(name: name);
  @override
  final EnumValueName name;

  /// Some other custom annotation.
  final List<String> annotations;

  @override
  Map<String, Object> get namedProps => {
    'name': name,
    'annotations': annotations,
  };
}

/// Enum value name
class EnumValueName extends Name with DataPrinter {
  /// Instantiate a enum value name definition. With [keepCase], the Dart name
  /// has the case of [name].
  EnumValueName({required super.name, this.keepCase = false});

  /// Whether another value of the enum has the same name in camel case.
  final bool keepCase;

  @override
  Map<String, Object?> get namedProps => {
    'name': name,
  };

  @override
  String normalize(String name) {
    final normalized = super.normalize(name);
    return escapeEnumMember(
      keepCase ? normalized : ReCase(normalized).camelCase,
    );
  }
}
