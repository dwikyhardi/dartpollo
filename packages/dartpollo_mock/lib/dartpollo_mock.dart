/// A fake GraphQL API with realistic data, made from a schema.
///
/// Start with [MockApi]. This library does not use `dart:io`, so it works in
/// Dart, Flutter and web tests. The server is in `server.dart`.
library;

import 'src/api.dart';

export 'src/api.dart' show MockApi;
export 'src/data/mutations.dart' show MutationPlan;
export 'src/engine/execute.dart' show FieldFailure;
export 'src/engine/schema.dart' show Schema, SchemaException;
export 'src/file.dart' show MockFile;
export 'src/link.dart' show MockLink, MockRequest, MockTimeoutException;
export 'src/settings.dart'
    show
        MockFailure,
        MockField,
        MockLimits,
        MockMutation,
        MockServerSettings,
        MockSettings,
        MockSettingsException,
        MockType,
        MockValue,
        MutationAction;
