import 'package:dartpollo_annotation/dartpollo_annotation.dart';
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

void main() {
  test('a dart_type in build.yaml may leave out its imports', () {
    DartType read(String yaml) => DartType.fromJson(loadYaml(yaml));

    expect(read('name: DateTime').name, 'DateTime');
    expect(read('name: DateTime').imports, isEmpty);
    expect(read('{name: A, imports: [package:a/a.dart]}').imports, [
      'package:a/a.dart',
    ]);
  });

  test('an option that no longer exists in build.yaml is ignored', () {
    final options = GeneratorOptions.fromJson({
      'optimize_document_nodes': true,
      'generate_helpers': false,
    });
    expect(options.generateHelpers, isFalse);
  });
}
