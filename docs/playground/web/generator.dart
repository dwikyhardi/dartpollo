import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:dartpollo_playground/bridge.dart';

import '../../../tool/introspection.dart';

/// The Web Worker's global scope.
@JS('self')
external _WorkerScope get _scope;

extension type _WorkerScope(JSObject _) implements JSObject {
  external JSFunction? onmessage;
  external void postMessage(JSString message);
}

extension type _Message(JSObject _) implements JSObject {
  external JSString get data;
}

/// Answers one JSON request with one JSON response carrying the same `id`.
///
/// - `{id, buildYaml, files}`: see [generate].
/// - `{id, introspection}`: the schema as `{sdl}`, or `{sdl: null}` when the
///   text is not an introspection result.
/// - `{id, introspectionQuery: true}`: the query to load a schema with, as
///   `{query}`, and the one for servers that refuse it, as `{olderQuery}`.
Future<void> _answer(String message) async {
  final request = jsonDecode(message) as Map<String, dynamic>;
  final introspection = request['introspection'] as String?;
  final Map<String, Object?> response;
  if (introspection != null) {
    response = {'sdl': _sdl(introspection)};
  } else if (request['introspectionQuery'] == true) {
    response = {
      'query': introspectionQuery,
      'olderQuery': olderIntrospectionQuery,
    };
  } else {
    response = await generate(
      request['buildYaml'] as String,
      (request['files'] as Map<String, dynamic>).cast<String, String>(),
    );
  }
  _scope.postMessage(jsonEncode({'id': request['id'], ...response}).toJS);
}

String? _sdl(String introspection) {
  try {
    return introspectionJsonToSdl(introspection);
  } on Object {
    return null;
  }
}

void main() {
  _scope.onmessage = ((_Message event) {
    unawaited(_answer(event.data.toDart));
  }).toJS;
}
