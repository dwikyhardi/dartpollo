import 'package:dartpollo_annotation/dartpollo_annotation.dart';
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

void main() {
  test('dartpollo_annotation exports GraphQLQuery', () {
    // Verify that the annotation package exports are accessible
    expect(GraphQLQuery, isNotNull);
  });

  test('a dart_type in build.yaml may leave out its imports', () {
    DartType read(String yaml) => DartType.fromJson(loadYaml(yaml));

    expect(read('name: DateTime').name, 'DateTime');
    expect(read('name: DateTime').imports, isEmpty);
    expect(read('{name: A, imports: [package:a/a.dart]}').imports, [
      'package:a/a.dart',
    ]);
  });

  test('a document can use more than 1,000 different names', () {
    for (var i = 0; i < 1001; i++) {
      expect(DocumentNodeHelpers.field('n$i').name.value, 'n$i');
    }
    expect(DocumentNodeHelpers.field('n0').name.value, 'n0');
  });
}
