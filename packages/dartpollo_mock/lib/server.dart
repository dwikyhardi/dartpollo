/// The server behind the `dartpollo_mock` command.
///
/// Tests do not need it. They use `dartpollo_mock.dart`, which works without
/// a network.
library;

export 'dartpollo_mock.dart';
export 'src/server/command.dart' show runCommand;
export 'src/server/mock_server.dart' show MockServer, MockServerException;
