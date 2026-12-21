import 'dart:async';
import 'dart:convert';
import 'dart:io' hide BytesBuilder;
import 'dart:math';
import 'dart:typed_data';

import 'package:gql_exec/gql_exec.dart' show GraphQLError;

import '../api.dart';
import '../data/store.dart';
import '../engine/execute.dart' show ExecutionResult, TooExpensive;
import '../engine/source.dart';
import '../file.dart';
import '../link.dart';
import '../settings.dart';
import 'control_api.dart';
import 'guard.dart';
import 'multipart.dart';
import 'page.g.dart';

/// A server that cannot start, with a message written for the developer.
class MockServerException implements Exception {
  const MockServerException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Serves a [MockApi] over HTTP, with a control page.
class MockServer {
  MockServer._(this._server, this._api, this._guard, this._log, this._state)
    : failures = [..._api.settings.failures] {
    _shared = _newLink(demo: false);
    _server.listen(
      (request) => unawaited(_handle(request)),
      onError: (Object e) => _log('Connection error: $e'),
    );
  }

  /// Starts the server. [token] is the password of the control page, which is
  /// required as soon as others can reach the server.
  static Future<MockServer> start(
    MockApi api, {
    String? token,
    void Function(String line)? log,
  }) async {
    final settings = api.settings.server;
    final guard = Guard(settings, token);
    if (guard.problem case final problem?) throw MockServerException(problem);
    final HttpServer server;
    try {
      server = await HttpServer.bind(settings.host, settings.port);
    } on SocketException catch (e) {
      throw MockServerException(
        'Cannot listen on ${settings.host}:${settings.port}: '
        '${e.osError?.message ?? e.message}. Choose another port with --port.',
      );
    }
    server
      ..idleTimeout = const Duration(seconds: 60)
      ..defaultResponseHeaders.clear();
    final stateFile = settings.demo ? null : settings.stateFile;
    final result = MockServer._(
      server,
      api,
      guard,
      log ?? (_) {},
      stateFile == null ? null : File(stateFile),
    );
    await result._loadState();
    return result;
  }

  /// How long a client may take to send the whole body, so that slow clients
  /// cannot hold every place of [MockLimits.openRequests].
  static const _bodyTimeout = Duration(seconds: 15);
  static const _uploadTimeout = Duration(minutes: 2);

  /// How long a client may take to read an answer, so that answers that
  /// nobody reads do not stay in memory.
  static const _answerTimeout = Duration(seconds: 30);

  /// How many bytes of answers may wait for their clients at the same time.
  static const _unsentBudget = 50000000;
  static const _smallAnswer = 10000;
  static const _maxVisitors = 200;
  static const _visitorBytes = 100000;
  static const _keptRequests = 200;

  /// Requests whose body is read or was read.
  final Expando<bool> _isRead = Expando();

  /// Bytes of answers that are not sent yet.
  int _unsent = 0;

  final HttpServer _server;
  final Guard _guard;
  final void Function(String line) _log;
  final File? _state;
  MockApi _api;
  int _open = 0;
  bool _isClosed = false;

  /// The failures that are used now, for all visitors.
  final List<MockFailure> failures;

  /// The data when all clients share it.
  late final MockLink _shared;

  /// The data of each visitor of a demo, the latest one last.
  final Map<String, MockLink> _visitors = {};

  MockApi get api => _api;
  int get port => _server.port;

  /// The address without a path.
  Uri get address {
    final host = _server.address.address;
    final isAny = host == '0.0.0.0' || host == '::';
    return Uri(scheme: 'http', host: isAny ? '127.0.0.1' : host, port: port);
  }

  Uri get graphQLAddress => address.replace(path: _api.settings.server.path);

  /// Continues with another schema or other settings. Data that was changed
  /// stays. The address needs a restart to change.
  void useApi(MockApi api) {
    if (!identical(api.settings, _api.settings)) {
      failures
        ..clear()
        ..addAll(api.settings.failures);
    }
    _api = api;
    for (final link in [_shared, ..._visitors.values]) {
      link.useApi(api);
    }
  }

  Future<void> close() async {
    _isClosed = true;
    await _server.close(force: true);
    await _saving;
    if (_isDirty) await _save();
  }

  // --- Data ------------------------------------------------------------------

  MockLink _newLink({required bool demo}) {
    final limits = _api.settings.limits;
    return MockLink(
      _api,
      keepVariables: _api.settings.server.logVariables,
      keepRequests: _keptRequests,
      failures: failures,
      store: MockStore(
        demo && limits.storedBytes > _visitorBytes
            ? MockLimits(
                storedObjects: limits.storedObjects,
                storedBytes: _visitorBytes,
              )
            : limits,
      ),
    );
  }

  /// The data that [address] sees.
  MockLink linkFor(String address) {
    if (!_api.settings.server.demo) return _shared;
    final link = _visitors.remove(address) ?? _newLink(demo: true);
    _visitors[address] = link;
    if (_visitors.length > _maxVisitors) _visitors.remove(_visitors.keys.first);
    return link;
  }

  bool _isDirty = false;
  Future<void>? _saving;

  Future<void> _loadState() async {
    final file = _state;
    if (file == null) return;
    final store = _shared.store;
    if (file.existsSync()) {
      try {
        store.load(
          jsonDecode(await file.readAsString()),
          _api.schema.types.keys.toSet(),
        );
        _log('Loaded ${store.changed.length} changed objects: ${file.path}');
      } on Object catch (e) {
        // Keep the file, because it can hold work of the team.
        final copy = await file.copy('${file.path}.broken');
        store.clear();
        _log(
          'Cannot read ${file.path}, so the data starts empty. The old file '
          'is in ${copy.path}. Reason: $e',
        );
      }
    }
    store.onChange = () {
      _isDirty = true;
      // One write for all changes that come shortly after each other.
      _saving ??= Future<void>.delayed(
        const Duration(milliseconds: 300),
        _save,
      ).whenComplete(() => _saving = null);
    };
  }

  Future<void> _save() async {
    final file = _state!;
    _isDirty = false;
    try {
      final next = File('${file.path}.new');
      await next.writeAsString(jsonEncode(_shared.store.toJson()), flush: true);
      await next.rename(file.path);
    } on FileSystemException catch (e) {
      _log('Cannot save the data: ${e.message} ${e.path ?? ''}');
    }
  }

  // --- Requests --------------------------------------------------------------

  Future<void> _handle(HttpRequest request) async {
    try {
      await _route(request);
    } on Refusal catch (e) {
      await _send(request, e.status, {
        'errors': [
          {'message': e.message},
        ],
      }, headers: e.headers);
    } on SocketException {
      // The client went away.
    } on HttpException {
      // The client went away.
    } on Object catch (e, stack) {
      _log('Unexpected error: $e\n$stack');
      try {
        await _send(request, 500, {
          'errors': [
            {'message': 'Unexpected error in the mock server. See its output.'},
          ],
        });
      } on Object {
        // The answer was already on its way.
      }
    }
  }

  Future<void> _route(HttpRequest request) async {
    final path = request.uri.path;
    if (path == '/healthz') {
      _answering(request);
      request.response.headers.contentType = ContentType.text;
      request.response.write('ok');
      await request.response.close();
      return;
    }
    final address = _guard.addressOf(request);
    _guard.checkRate(address, _api.settings.limits.requestsPerMinute);
    if (path == _api.settings.server.path) {
      await _graphQL(request, address);
      return;
    }
    if (path == '/' || path == '/control') {
      _guard.checkHost(request);
      _answering(request);
      await request.response.redirect(Uri(path: '/control/'));
      return;
    }
    if (!path.startsWith('/control/')) {
      throw Refusal(
        404,
        'Nothing is here. GraphQL is at ${_api.settings.server.path} and the '
        'control page at /control/.',
      );
    }
    _guard
      ..checkHost(request)
      ..checkOrigin(request);
    if (path.startsWith('/control/api/')) {
      await _control(request, address);
      return;
    }
    final file = controlPage[path.substring('/control/'.length)];
    if (file == null) throw const Refusal(404, 'There is no such file.');
    if (request.method != 'GET' && request.method != 'HEAD') {
      throw const Refusal(405, 'Use GET.', {'allow': 'GET, HEAD'});
    }
    final (type, text) = file;
    final bytes = utf8.encode(text);
    _answering(request);
    request.response.headers
      ..set('content-type', type)
      ..set('cache-control', 'no-store')
      ..set('x-content-type-options', 'nosniff')
      ..set('referrer-policy', 'no-referrer')
      ..set('cross-origin-resource-policy', 'same-origin')
      ..set(
        'content-security-policy',
        "default-src 'none'; script-src 'self'; style-src 'self'; "
            "img-src 'self' data:; connect-src 'self'; form-action 'none'; "
            "base-uri 'none'; frame-ancestors 'none'",
      )
      ..contentLength = bytes.length;
    if (request.method != 'HEAD') request.response.add(bytes);
    await request.response.close();
  }

  Future<void> _control(HttpRequest request, String address) async {
    final access = _guard.access(request, address);
    final body = request.method == 'GET'
        ? const <String, Object?>{}
        : await _json(request);
    final result = ControlApi(this, linkFor(address), access).run(
      request.method,
      request.uri.path.substring('/control/api/'.length),
      _query(request),
      body,
    );
    await _send(request, 200, result);
  }

  Future<void> _graphQL(HttpRequest request, String address) async {
    _checkWebsite(request);
    final headers = _corsHeaders(request);
    if (request.method == 'OPTIONS') {
      _answering(request);
      headers.forEach(request.response.headers.set);
      request.response.statusCode = 204;
      await request.response.close();
      return;
    }
    if (_open >= _api.settings.limits.openRequests) {
      throw Refusal(503, 'The mock server is busy. Try again in a moment.', {
        ...headers,
        'retry-after': '1',
      });
    }
    _open++;
    try {
      await _answer(request, address, headers);
    } on Refusal catch (e) {
      // Websites can only read the reason with these headers.
      throw Refusal(e.status, e.message, {...headers, ...e.headers});
    } finally {
      _open--;
    }
  }

  Future<void> _answer(
    HttpRequest request,
    String address,
    Map<String, String> headers,
  ) async {
    final Map<String, Object?> body;
    switch (request.method) {
      case 'POST' when _isForm(request):
        body = await _form(request);
      case 'POST':
        body = await _json(request);
      case 'GET':
        final limit = _api.settings.limits.bodyBytes;
        if (request.uri.query.length > limit) {
          throw Refusal(
            414,
            'The address is longer than $limit characters, the limit of this '
            'server. Send the operation with POST.',
          );
        }
        final query = _query(request);
        final variables = query['variables'];
        body = {
          ...query,
          if (variables != null && variables.isNotEmpty)
            'variables': _decode(variables, 'variables'),
        };
      default:
        throw const Refusal(405, 'Send operations with POST.', {
          'allow': 'GET, POST, OPTIONS',
        });
    }
    final query = body['query'];
    final name = body['operationName'];
    final variables = body['variables'] ?? const <String, Object?>{};
    if (query is! String || query.isEmpty) {
      throw const Refusal(
        400,
        'There is no "query". Send JSON such as {"query": "{ __typename }"}.',
      );
    }
    if (name is! String?) {
      throw const Refusal(400, '"operationName" must be a text.');
    }
    if (variables is! Map<String, Object?>) {
      throw const Refusal(400, '"variables" must be an object.');
    }
    final link = linkFor(address);
    final reply = await link.answer(
      _api.read(query),
      operationName: name == '' ? null : name,
      variables: variables,
      onlyQueries: request.method == 'GET',
    );
    _log(_line(link.requests.last));
    if (reply.status == 0) {
      final socket = await request.response.detachSocket(writeHeaders: false);
      socket.destroy();
      return;
    }
    final wantsNewType =
        request.headers[HttpHeaders.acceptHeader]?.any(
          (v) => v.contains('application/graphql-response+json'),
        ) ??
        false;
    final status = wantsNewType && reply.status == 200 && !reply.result.hasData
        ? 400
        : reply.status;
    await _send(
      request,
      status,
      _encodable(reply.result),
      headers: headers,
      type: wantsNewType
          ? 'application/graphql-response+json; charset=utf-8'
          : 'application/json; charset=utf-8',
    );
  }

  /// The result as JSON. A custom function can return values JSON has no form
  /// for, which is reported like an error of the operation.
  Object _encodable(ExecutionResult result) {
    try {
      return _encode(result.toJson());
      // ignore: avoid_catching_errors, it is how jsonEncode reports bad input
    } on JsonUnsupportedObjectError catch (e) {
      return ExecutionResult.failed([
        GraphQLError(
          message:
              'A value cannot be sent as JSON: ${e.unsupportedObject}. Return '
              'text, numbers, true, false, lists or maps.',
        ),
      ]).toJson();
    }
  }

  String _line(MockRequest request) {
    // The name comes from outside, so keep it to one harmless word.
    final name = request.operationName?.replaceAll(RegExp(r'\W'), '?') ?? '';
    final what = name.isEmpty
        ? request.fields.take(3).join(', ')
        : name.substring(0, name.length > 80 ? 80 : name.length);
    return [
      request.type ?? 'invalid',
      what,
      if (request.status == 0) 'no answer' else '${request.status}',
      '${request.duration.inMilliseconds} ms',
      if (request.errorCount > 0)
        '${request.errorCount} ${request.errorCount == 1 ? 'error' : 'errors'}',
      if (request.failures.isNotEmpty) '[${request.failures.join('; ')}]',
    ].where((part) => part.isNotEmpty).join('  ');
  }

  /// Refuses websites that are not in "origins". Refusing to share the answer
  /// is not enough: a browser sends forms and plain text to any website
  /// without asking it first, and the server would still do the work.
  void _checkWebsite(HttpRequest request) {
    final allowed = _api.settings.server.origins;
    final origin = request.headers.value('origin');
    final isRefused = origin == null
        // Requests for images and scripts have no Origin.
        ? request.headers.value('sec-fetch-site') == 'cross-site' &&
              !allowed.contains('*')
        : !Guard.allowsOrigin(allowed, origin) && !Guard.isOwn(origin, request);
    if (!isRefused) return;
    final shown = (origin ?? 'a website').replaceAll(RegExp(r'[^!-~]'), '?');
    _log(
      'Refused a request from ${shown.length > 100 ? shown.substring(0, 100) : shown}. '
      'Add it to "origins" under "server" in the settings to allow it.',
    );
    throw const Refusal(
      403,
      'This website may not use the mock server. Add it to "origins" under '
      '"server" in the settings.',
      {'vary': 'Origin'},
    );
  }

  /// The parameters of the address. Throws a [Refusal] when they are not
  /// UTF-8.
  static Map<String, String> _query(HttpRequest request) {
    try {
      return request.uri.queryParameters;
    } on FormatException {
      throw const Refusal(400, 'The address is not UTF-8 text.');
    }
  }

  Map<String, String> _corsHeaders(HttpRequest request) {
    final origin = request.headers.value('origin');
    // Pages of the server itself need nothing, and others were checked.
    if (origin == null || Guard.isOwn(origin, request)) return const {};
    final isOpen = _api.settings.server.origins.contains('*');
    final asked = request.headers.value('access-control-request-headers');
    return {
      'access-control-allow-origin': isOpen ? '*' : origin,
      if (!isOpen) 'vary': 'Origin',
      if (request.method == 'OPTIONS') ...{
        'access-control-allow-methods': 'GET, POST, OPTIONS',
        'access-control-allow-headers': ?asked,
        'access-control-max-age': '600',
      },
    };
  }

  // --- Reading and writing ---------------------------------------------------

  Future<Map<String, Object?>> _json(HttpRequest request) async {
    final type = request.headers.contentType;
    if (type?.mimeType != 'application/json') {
      throw const Refusal(
        415,
        'Send JSON with the header "Content-Type: application/json".',
      );
    }
    final bytes = BytesBuilder(copy: false);
    await _read(
      request,
      _api.settings.limits.bodyBytes,
      _bodyTimeout,
    ).forEach(bytes.add);
    return _operation(bytes.takeBytes());
  }

  /// The body, up to [limit] bytes. A body that is a little larger is read to
  /// the end, because a client that is still sending does not see the answer.
  Stream<List<int>> _read(
    HttpRequest request,
    int limit,
    Duration time,
  ) async* {
    final tooLarge = Refusal(
      413,
      'The request is larger than $limit bytes, the limit of this server.',
      const {'connection': 'close'},
    );
    final end = limit * 4;
    if (request.contentLength > end) throw tooLarge;
    var length = 0;
    _isRead[request] = true;
    final chunks = StreamIterator(request);
    // One deadline for the whole body. A client that sends a byte now and
    // then must not keep its place.
    final watch = Stopwatch()..start();
    try {
      while (await chunks.moveNext().timeout(time - watch.elapsed)) {
        final chunk = chunks.current;
        length += chunk.length;
        if (length > end) throw tooLarge;
        if (length <= limit) yield chunk;
      }
    } on TimeoutException {
      throw const Refusal(408, 'The request took too long to arrive.', {
        'connection': 'close',
      });
    }
    // The body is not cancelled when it is refused: that would close the
    // connection before the answer is sent. The server closes it after the
    // answer, because the body was not read to the end.
    if (length > limit) throw tooLarge;
  }

  static bool _isForm(HttpRequest request) =>
      request.headers.contentType?.mimeType == 'multipart/form-data';

  /// Reads an operation with files, as described in
  /// https://github.com/jaydenseric/graphql-multipart-request-spec
  Future<Map<String, Object?>> _form(HttpRequest request) async {
    final boundary = request.headers.contentType?.parameters['boundary'] ?? '';
    if (boundary.isEmpty || boundary.length > 70) {
      throw const Refusal(
        400,
        'The header "Content-Type: multipart/form-data" needs a "boundary".',
      );
    }
    final limits = _api.settings.limits;
    final reader = MultipartReader(
      _read(request, limits.uploadBytes, _uploadTimeout),
      boundary,
    );
    Map<String, Object?>? operation;
    Map<String, List<String>>? places;
    final files = <String, MockFile>{};
    var textBytes = 0;

    Future<Uint8List> text() async {
      final bytes = BytesBuilder();
      await reader.read((piece) {
        textBytes += piece.length;
        if (textBytes > limits.bodyBytes) {
          throw Refusal(
            413,
            'The operation is larger than ${limits.bodyBytes} bytes, the '
            'limit of this server.',
            const {'connection': 'close'},
          );
        }
        bytes.add(piece);
      });
      return bytes.takeBytes();
    }

    try {
      while (true) {
        final headers = await reader.next();
        if (headers == null) break;
        final HeaderValue disposition;
        try {
          disposition = HeaderValue.parse(headers['content-disposition'] ?? '');
        } on HttpException {
          throw const Refusal(400, 'A part of the form has broken headers.');
        }
        final name = disposition.parameters['name'];
        if (operation == null) {
          if (name != 'operations') break;
          operation = _operation(await text());
        } else if (places == null) {
          if (name != 'map') break;
          places = _places(await text());
        } else if (places.containsKey(name) && !files.containsKey(name)) {
          var size = 0;
          await reader.read((piece) => size += piece.length);
          files[name!] = MockFile(
            // Clients write a quote as %22.
            name: disposition.parameters['filename']?.replaceAll('%22', '"'),
            type:
                headers['content-type']?.split(';').first.trim() ??
                MockFile.defaultType,
            size: size,
          );
        }
      }
    } on FormatException catch (e) {
      throw Refusal(400, 'The form cannot be read. ${e.message}');
    } finally {
      await reader.finish();
    }
    if (operation == null || places == null) {
      throw const Refusal(
        400,
        'A request with files starts with the fields "operations" and "map", '
        'in this order.',
      );
    }
    for (final MapEntry(key: name, value: paths) in places.entries) {
      final file = files[name];
      if (file == null) {
        throw Refusal(400, 'The file "$name" is in "map", but was not sent.');
      }
      for (final path in paths) {
        _place(file, operation, path);
      }
    }
    return operation;
  }

  Map<String, List<String>> _places(Uint8List bytes) {
    final json = _decode(_text(bytes), 'field "map"');
    if (json is Map<String, Object?>) {
      final places = {
        for (final MapEntry(:key, :value) in json.entries)
          if (value is List && value.every((path) => path is String))
            key: value.cast<String>(),
      };
      if (places.length == json.length) return places;
    }
    throw const Refusal(
      400,
      'The field "map" must look like {"0": ["variables.file"]}.',
    );
  }

  /// Puts [file] where [path] points to, such as `variables.files.0`.
  static void _place(
    MockFile file,
    Map<String, Object?> operation,
    String path,
  ) {
    final keys = path.split('.');
    Object? target = operation;
    for (final key in keys.take(keys.length - 1)) {
      target = switch (target) {
        Map() => target[key],
        List() => target.elementAtOrNull(int.tryParse(key) ?? target.length),
        _ => null,
      };
    }
    final last = keys.last;
    final index = int.tryParse(last) ?? -1;
    if (target is Map && target.containsKey(last) && target[last] == null) {
      target[last] = file;
    } else if (target is List &&
        index >= 0 &&
        index < target.length &&
        target[index] == null) {
      target[index] = file;
    } else {
      throw Refusal(
        400,
        'The field "map" points to "$path", but "operations" has no null '
        'there.',
      );
    }
  }

  static String _text(Uint8List bytes) {
    try {
      return utf8.decode(bytes);
    } on FormatException {
      throw const Refusal(400, 'The request is not UTF-8 text.');
    }
  }

  Map<String, Object?> _operation(Uint8List bytes) {
    final json = _decode(_text(bytes), 'request');
    if (json is List) {
      throw const Refusal(400, 'Send one operation at a time, not a list.');
    }
    if (json is! Map<String, Object?>) {
      throw const Refusal(400, 'The request must be a JSON object.');
    }
    return json;
  }

  Object? _decode(String text, String what) {
    if (nestingOf(text) > maxNesting) {
      throw Refusal(400, 'The $what is nested too deeply.');
    }
    try {
      return jsonDecode(text);
    } on FormatException {
      throw Refusal(400, 'The $what is not valid JSON.');
    }
  }

  Future<void> _send(
    HttpRequest request,
    int status,
    Object body, {
    Map<String, String> headers = const {},
    String type = 'application/json; charset=utf-8',
  }) async {
    if (_isClosed) return;
    var bytes = body is List<int> ? body : _encode(body);
    var answer = (status, headers, type);
    // An answer stays in memory until the client has read it, so large ones
    // wait in a budget for the whole server. Small answers always go out.
    final budget = max(_unsentBudget, _api.settings.limits.responseBytes);
    if (bytes.length > _smallAnswer && _unsent + bytes.length > budget) {
      answer = (
        503,
        {...headers, 'retry-after': '1'},
        'application/json; charset=utf-8',
      );
      bytes = utf8.encode(
        jsonEncode({
          'errors': [
            {'message': 'The mock server is busy. Try again in a moment.'},
          ],
        }),
      );
    }
    _answering(request);
    final response = request.response..statusCode = answer.$1;
    answer.$2.forEach(response.headers.set);
    response.headers
      ..set('content-type', answer.$3)
      ..set('cache-control', 'no-store')
      ..set('x-content-type-options', 'nosniff')
      ..contentLength = bytes.length;
    final size = bytes.length;
    _unsent += size;
    try {
      response.add(bytes);
      await response.close();
    } finally {
      _unsent -= size;
    }
  }

  /// Call before answering. dart:io would otherwise read the rest of the body
  /// first, for as long as the client sends it. A body that was not read is
  /// left unread, and dart:io closes the connection after the answer.
  void _answering(HttpRequest request) {
    request.response.deadline = _answerTimeout;
    if (_isRead[request] == null) request.listen(null).pause();
  }

  /// [body] as JSON, or an error when it is larger than the size limit. The
  /// executor counts the size too, but this counts every byte that is written,
  /// and stops as soon as the limit is passed.
  Uint8List _encode(Object body) {
    final limit = _api.settings.limits.responseBytes;
    final bytes = BytesBuilder();
    final json = JsonUtf8Encoder(
      null,
      null,
      1 << 16,
    ).startChunkedConversion(_LimitedSink(bytes, limit));
    try {
      json
        ..add(body)
        ..close();
    } on _TooLarge {
      return utf8.encode(
        jsonEncode({
          'errors': [
            {'message': TooExpensive.bytes(limit).message},
          ],
        }),
      );
    }
    return bytes.takeBytes();
  }
}

class _TooLarge implements Exception {
  const _TooLarge();
}

/// Collects bytes up to [limit], then throws [_TooLarge].
class _LimitedSink implements Sink<List<int>> {
  _LimitedSink(this.bytes, this.limit);

  final BytesBuilder bytes;
  final int limit;

  @override
  void add(List<int> chunk) {
    if (bytes.length + chunk.length > limit) throw const _TooLarge();
    bytes.add(chunk);
  }

  @override
  void close() {}
}
