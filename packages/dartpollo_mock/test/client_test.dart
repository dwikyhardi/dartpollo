@TestOn('vm')
library;

import 'dart:io';

import 'package:dartpollo/dartpollo.dart';
import 'package:dartpollo_mock/server.dart';
import 'package:gql_exec/gql_exec.dart' show GraphQLError;
import 'package:gql_link/gql_link.dart';
import 'package:test/test.dart';

// The types that dartpollo_generator made for the example.
// ignore_for_file: avoid_relative_lib_imports
import '../example/lib/__generated__/add_review.graphql.dart';
import '../example/lib/__generated__/product.graphql.dart';
import '../example/lib/__generated__/products.graphql.dart';

void main() {
  final api = MockApi(
    File('example/schema.graphql').readAsStringSync(),
    settings: const MockSettings(
      server: MockServerSettings(port: 0),
      failures: [MockFailure(field: 'Review.text', error: 'x', chance: 0.5)],
    ),
  );

  /// Sends the same operations, and returns everything that came back.
  Future<List<Object?>> use(DartpolloClient client) async {
    final products = await client.execute(
      ProductsQuery(variables: ProductsArguments(stock: Stock.low)),
    );
    final id = products.data!.products.first.id;
    final added = await client.execute(
      AddReviewMutation(
        variables: AddReviewArguments(
          input: AddReviewInput(productId: id, author: 'Ada', rating: 5),
        ),
      ),
    );
    final product = await client.execute(
      ProductQuery(variables: ProductArguments(id: id)),
    );
    expect(product.data!.product!.reviews.nodes.first.author, 'Ada');
    expect(product.errors, isNotEmpty);
    return [
      for (final response in [products, added, product]) ...[
        response.data,
        // Without locations: generated documents do not know their lines.
        [
          for (final e in response.errors ?? const <GraphQLError>[])
            '${e.path} ${e.message}',
        ],
      ],
    ];
  }

  test('the server and the test link give a client the same', () async {
    final server = await MockServer.start(api);
    final overHttp = DartpolloClient('${server.graphQLAddress}');
    addTearDown(() async {
      overHttp.dispose();
      await server.close();
    });
    expect(
      await use(overHttp),
      await use(DartpolloClient.fromLink(api.link())),
    );
  });

  test('an HTTP error is the same kind of exception', () async {
    final server = await MockServer.start(api);
    addTearDown(server.close);
    server.failures.add(const MockFailure(status: 503));
    final overHttp = DartpolloClient('${server.graphQLAddress}');
    addTearDown(overHttp.dispose);
    final link = api.link()..fail(const MockFailure(status: 503));
    for (final client in [overHttp, DartpolloClient.fromLink(link)]) {
      await expectLater(
        client.execute(ProductsQuery(variables: ProductsArguments())),
        throwsA(isA<ServerException>()),
      );
    }
  });
}
