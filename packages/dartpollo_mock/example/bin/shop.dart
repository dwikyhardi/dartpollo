import 'package:dartpollo/dartpollo.dart';
import 'package:dartpollo_mock_example/__generated__/add_review.graphql.dart';
import 'package:dartpollo_mock_example/__generated__/product.graphql.dart';
import 'package:dartpollo_mock_example/__generated__/products.graphql.dart';

/// Start the mock server first: `dart run dartpollo_mock schema.graphql`.
Future<void> main(List<String> arguments) async {
  final client = DartpolloClient(
    arguments.firstOrNull ?? 'http://127.0.0.1:4000/graphql',
  );
  final products = await client.execute(
    ProductsQuery(variables: ProductsArguments(limit: 3)),
  );
  for (final product in products.data!.products) {
    print('${product.id}  ${product.name}  ${product.price}');
  }

  final id = products.data!.products.first.id;
  await client.execute(
    AddReviewMutation(
      variables: AddReviewArguments(
        input: AddReviewInput(
          productId: id,
          author: 'Ada',
          rating: 5,
          text: 'The mock server remembers this.',
        ),
      ),
    ),
  );
  final product = await client.execute(
    ProductQuery(variables: ProductArguments(id: id)),
  );
  final reviews = product.data!.product!.reviews;
  print('\n${reviews.totalCount} reviews, the newest first:');
  for (final review in reviews.nodes) {
    print('${review.rating}/5  ${review.author}: ${review.text}');
  }
  client.dispose();
}
