import 'dart:io';

import 'package:test/test.dart';

String _field(String path, String name) => RegExp(
  '^$name: *(.+)\$',
  multiLine: true,
).firstMatch(File(path).readAsStringSync())!.group(1)!.trim();

void main() {
  test('requires the annotation release of this checkout', () {
    // The generator reads build.yaml with the annotation's code, so a fix there
    // reaches users only when the generator stops accepting older releases.
    expect(
      _field('pubspec.yaml', '  dartpollo_annotation'),
      '^${_field('../dartpollo_annotation/pubspec.yaml', 'version')}',
    );
  });
}
