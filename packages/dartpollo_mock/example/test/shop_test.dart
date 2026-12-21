import 'dart:io';

import 'package:dartpollo/dartpollo.dart';
import 'package:dartpollo_mock/dartpollo_mock.dart';
import 'package:dartpollo_mock_example/__generated__/add_review.graphql.dart';
import 'package:dartpollo_mock_example/__generated__/product.graphql.dart';
import 'package:dartpollo_mock_example/__generated__/products.graphql.dart';
import 'package:test/test.dart';

void main() {
  // Reading the schema once is enough for all tests.
  final api = MockApi(File('schema.graphql').readAsStringSync());
  late MockLink mock;
  late DartpolloClient client;

  setUp(() {
    mock = api.link();
    client = DartpolloClient.fromLink(mock);
  });

  test('shows products', () async {
    mock.update('Product', 'Product-1', {'name': 'Blue mug'});

    final response = await client.execute(
      ProductsQuery(variables: ProductsArguments(limit: 2)),
    );

    expect(response.data!.products, hasLength(2));
    expect(response.data!.products.first.name, 'Blue mug');
    expect(mock.requestsOf('Products').single.variables!['limit'], 2);
  });

  test('a new review is shown', () async {
    await client.execute(
      AddReviewMutation(
        variables: AddReviewArguments(
          input: AddReviewInput(
            productId: 'Product-1',
            author: 'Ada',
            rating: 5,
          ),
        ),
      ),
    );

    final response = await client.execute(
      ProductQuery(variables: ProductArguments(id: 'Product-1')),
    );

    expect(response.data!.product!.reviews.nodes.first.author, 'Ada');
  });

  test('shows an error', () async {
    mock.fail(
      const MockFailure(operation: 'Products', error: 'Try again later'),
    );

    final response = await client.execute(
      ProductsQuery(variables: ProductsArguments()),
    );

    expect(response.hasErrors, isTrue);
    expect(response.errors!.single.message, 'Try again later');
  });

  test('shows an empty list', () async {
    mock.fail(const MockFailure(field: 'Query.products', empty: true));

    final response = await client.execute(
      ProductsQuery(variables: ProductsArguments()),
    );

    expect(response.data!.products, isEmpty);
  });
}
