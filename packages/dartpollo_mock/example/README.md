# dartpollo_mock example

A small shop that has no backend yet. The types in `lib/__generated__/` come from `dartpollo_generator`.

Start the mock server, then run the app in a second terminal:

```shell
dart pub get
dart run dartpollo_mock
dart run bin/shop.dart
```

The tests use the same schema and operations, without a server or network:

```shell
dart test
```
