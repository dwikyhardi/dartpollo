## 0.1.0-alpha.1

- First version: a mock GraphQL server from a schema, with realistic and repeatable data, filters, paging and Relay connections
- `MockApi` and `MockLink` answer operations in tests, without a server or network
- File uploads with the GraphQL multipart request format. Results show the name, type and size of the file.
- Failure controls, remembered mutations, and settings in YAML or Dart
- The `dartpollo_mock` command with reload, a starter settings file and a control page
- Files for self-hosting: `Dockerfile` and `compose.yaml`
- In a browser, only pages on this computer may use the server: `localhost`, `127.0.0.1` and `[::1]` on any port. `origins` allows more, and other websites get 403.
- Limits, so that one request cannot use up the memory or time of the server: `responseBytes` for the size of an answer (10 MB), 50 errors in variables and 100 in an operation, as in `graphql-js`, and 200 levels of nesting, counting fragments. A request must arrive within 15 seconds, or 2 minutes with files (408), and a GET address may not be longer than `bodyBytes` (414). A client must read its answer within 30 seconds, and answers that wait for their clients share 50 MB (503).
