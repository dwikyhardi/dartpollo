import 'package:dartpollo_generator/generator/data_printer.dart';
import 'package:dartpollo_generator/generator/helpers.dart';
import 'package:equatable/equatable.dart';

/// Abstract definition of an entity.
abstract class Definition extends Equatable with DataPrinter {
  /// Instantiate a definition.
  Definition({required this.name});

  /// The definition name.
  final Name name;
}

/// Abstract name of an entity.
abstract class Name extends Equatable with DataPrinter {
  /// Instantiate a name.
  const Name({required this.name});

  /// Raw name string
  final String name;

  /// Name suitable for code printing
  String get namePrintable => normalize(name);

  /// The name as a part of a longer name.
  String get dartTypeSafe => normalize(name).replaceAll(RegExp(r'[<>?]'), '');

  /// type name safe to use for dart
  String get parserSafe {
    final namePrintable = normalize(name);
    final reGeneric = RegExp(r'<([\S]*)>');
    final reNull = RegExp(r'[?]');

    return [
      namePrintable.replaceAll(reGeneric, '').replaceAll(reNull, 'Nullable'),
      reGeneric
          .allMatches(namePrintable)
          .map((e) => e.group(1))
          .join()
          .replaceAll(reNull, 'Nullable'),
    ].join();
  }

  /// Name normalization function
  String normalize(String name) => normalizeName(name);
}
