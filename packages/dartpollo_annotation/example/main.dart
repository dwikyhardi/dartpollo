// ignore_for_file: avoid_print
import 'package:dartpollo_annotation/dartpollo_annotation.dart';
import 'package:gql/ast.dart';
import 'package:gql/language.dart';
import 'package:json_annotation/json_annotation.dart';

/// A query as `dartpollo_generator` writes it, but by hand and with a map as
/// its response type.
class ViewerQuery extends GraphQLQuery<Map<String, dynamic>, JsonSerializable> {
  @override
  final DocumentNode document = parseString(
    'query Viewer { viewer { login } }',
  );

  @override
  final String operationName = 'Viewer';

  @override
  List<Object?> get props => [document, operationName];

  @override
  Map<String, dynamic> parse(Map<String, dynamic> json) => json;
}

void main() {
  final query = ViewerQuery();
  final response = GraphQLResponse(
    data: query.parse({
      'viewer': {'login': 'octocat'},
    }),
  );

  print('${query.operationName}: ${response.data}, ${response.hasErrors}');
}
