import 'package:gql/ast.dart';
import 'package:gql_exec/gql_exec.dart';

export 'package:gql_exec/gql_exec.dart' show ErrorLocation, GraphQLError;

/// The position of [name] in its source, moved left by [back] characters to
/// reach the start of the node that the name belongs to.
List<ErrorLocation>? locate(Iterable<NameNode?> names, {int back = 0}) {
  final locations = <ErrorLocation>[];
  for (final name in names) {
    final start = name?.span?.start;
    if (start == null) continue;
    final column = start.column + 1 - back;
    locations.add(
      ErrorLocation(line: start.line + 1, column: column < 1 ? 1 : column),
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
