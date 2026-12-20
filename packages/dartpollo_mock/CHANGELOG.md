## 0.1.0-alpha.1

- First version: a mock GraphQL server from a schema, with realistic and repeatable data, filters, paging and Relay connections
- `MockApi` and `MockLink` answer operations in tests, without a server or network
- File uploads with the GraphQL multipart request format. Results show the name, type and size of the file.
- Failure controls, remembered mutations, and settings in YAML or Dart
- The `dartpollo_mock` command with reload, a starter settings file and a control page
- Files for self-hosting: `Dockerfile` and `compose.yaml`
