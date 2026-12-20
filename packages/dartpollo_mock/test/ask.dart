import 'package:dartpollo_mock/dartpollo_mock.dart';
import 'package:test/test.dart';

typedef Json = Map<String, Object?>;

extension Ask on MockLink {
  /// The data of [query]. Fails the test when there are errors.
  Future<Json> ask(String query, [Json variables = const {}]) async {
    final result = (await answer(api.read(query), variables: variables)).result;
    expect(result.errors.map((e) => e.message), isEmpty);
    return result.data!;
  }

  Future<List<String>> errors(String query, [Json variables = const {}]) async {
    final reply = await answer(api.read(query), variables: variables);
    return [for (final error in reply.result.errors) error.message];
  }
}
