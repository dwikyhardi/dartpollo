import 'package:gql/ast.dart';
import 'package:gql_exec/gql_exec.dart';

import 'source.dart';

export 'package:gql_exec/gql_exec.dart' show ErrorLocation, GraphQLError;

/// The positions of [names] in their source, moved left by [back] tokens to
/// reach the start of the nodes that the names belong to.
List<ErrorLocation>? locate(Iterable<NameNode?> names, {int back = 0}) {
  final locations = <ErrorLocation>[];
  for (final name in names) {
    final at = name?.span?.start;
    if (at == null) continue;
    final start = back == 0 ? at : tokenBefore(at, back);
    locations.add(
      ErrorLocation(line: start.line + 1, column: start.column + 1),
    );
  }
  return locations.isEmpty ? null : locations;
}

/// The JSON form of [error], as it appears in a response.
Map<String, Object?> errorToJson(GraphQLError error) => {
  'message': error.message,
  if (error.locations case final locations?)
    'locations': [
      for (final l in locations) {'line': l.line, 'column': l.column},
    ],
  'path': ?error.path,
  'extensions': ?error.extensions,
};
