import 'dart:async';
import 'dart:convert';
import 'dart:io' hide BytesBuilder;
import 'dart:typed_data';

import '../api.dart';
import '../data/store.dart';
import '../file.dart';
import '../link.dart';
import '../settings.dart';
import '../settings_check.dart' show allowedHostProblem;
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
///
/// It is a tool for development on this computer. By default only this
/// computer can reach it, and with [MockServerSettings.lan] also devices on
/// the same network. Never put it on the internet.
class MockServer {
  MockServer._(
    this._servers,
    this._settings,
    this._log,
    this._addresses,
    this.folder,
    this.saveSchema,
    this._whyCannotSave,
  ) : failures = [],
      _names = _hostNames(),
      _namesRead = DateTime.now() {
    for (final server in _servers) {
      server
        ..idleTimeout = const Duration(seconds: 60)
        ..defaultResponseHeaders.clear()
        ..listen(
          (request) => unawaited(_handle(request)),
          onError: (Object e) => _log('Connection error: $e'),
        );
    }
  }

  /// Starts the server.
  static Future<MockServer> start(
    MockApi api, {
    void Function(String line)? log,
  }) async {
    final server = await _start(api.settings.server, log, null, null, null);
    try {
      await server._use(api);
    } on MockServerException {
      await server.close();
      rethrow;
    }
    return server;
  }

  /// Starts without a schema, for the command. GraphQL answers 503 and the
  /// control page asks for a schema, which [saveSchema] writes to a file in
  /// [folder]. [whyCannotSave] says why the server would not use a saved
  /// file, or returns null. Call [useApi] once the schema is read.
  static Future<MockServer> startWithoutSchema(
    MockServerSettings settings, {
    required String folder,
    required String Function(String fileName, String text) saveSchema,
    String? Function()? whyCannotSave,
    void Function(String line)? log,
  }) => _start(settings, log, folder, saveSchema, whyCannotSave);

  static Future<MockServer> _start(
    MockServerSettings settings,
    void Function(String line)? log,
    String? folder,
    String Function(String fileName, String text)? saveSchema,
    String? Function()? whyCannotSave,
  ) async {
    if (settings.port case final port? when port < 0 || port > 65535) {
      throw MockServerException('"port" must be from 0 to 65535, not $port.');
    }
    for (final name in settings.allowedHosts) {
      if (allowedHostProblem(name) case final problem?) {
        throw MockServerException(problem);
      }
    }
    final addresses = settings.lan
        ? await _readAddresses()
        : const <InternetAddress>[];
    final servers = await _bind(settings, _probed(addresses));
    return MockServer._(
      servers,
      settings,
      log ?? (_) {},
      addresses,
      folder,
      saveSchema,
      whyCannotSave,
    );
  }

  /// The network addresses of this computer.
  static Future<List<InternetAddress>> _readAddresses() async {
    try {
      return [
        for (final face in await NetworkInterface.list()) ...face.addresses,
      ];
    } on SocketException {
      // Without the list, phones still work with the address the computer
      // shows in its network settings.
      return const [];
    }
  }

  /// The addresses that phones use.
  // shortcut: phones get IPv4 addresses only, which every Wi-Fi has. Add IPv6
  // ones when someone needs them.
  static List<InternetAddress> _forPhones(List<InternetAddress> addresses) => [
    for (final address in addresses)
      if (address.type == InternetAddressType.IPv4 &&
          !address.isLoopback &&
          !address.isLinkLocal)
        address,
  ];

  /// The addresses where another program could take the requests of
  /// phones: all but loopback and link-local ones.
  static List<InternetAddress> _probed(List<InternetAddress> addresses) => [
    for (final address in addresses)
      if (!address.isLoopback && !address.isLinkLocal) address,
  ];

  /// The name of this computer on the network: the first part of its host
  /// name with ".local", which the computer answers itself (Bonjour). The
  /// host name alone is asked from the network, which a website can control.
  static Set<String> _hostNames() => {
    '${Platform.localHostname.toLowerCase().split('.').first}.local',
  };

  /// The first ports that are tried when no port is chosen.
  static const _defaultPort = 4000;
  static const _portsToTry = 20;

  static Future<List<HttpServer>> _bind(
    MockServerSettings settings,
    List<InternetAddress> probed,
  ) async {
    final chosen = settings.port;
    final ports = chosen != null
        ? [chosen]
        : [for (var i = 0; i < _portsToTry; i++) _defaultPort + i, 0];
    for (final port in ports) {
      final servers = await _bindPort(port, lan: settings.lan, probed: probed);
      if (servers != null) return servers;
    }
    throw MockServerException(
      chosen == null
          ? 'Cannot find a free port. Choose one with --port, such as '
                '--port 8040.'
          : 'Port $chosen is in use by another program. Stop that program, '
                'or choose another port with --port, such as '
                '--port ${chosen + 1}.',
    );
  }

  /// Listens on [port], or returns null when it is taken.
  static Future<List<HttpServer>?> _bindPort(
    int port, {
    required bool lan,
    List<InternetAddress> probed = const [],
  }) async {
    if (port != 0 && await _isAnswering(port, probed)) return null;
    try {
      if (lan) {
        try {
          // One socket for IPv6 and IPv4.
          return [await HttpServer.bind(InternetAddress.anyIPv6, port)];
        } on SocketException {
          if (!await _hasIPv6()) {
            return [await HttpServer.bind(InternetAddress.anyIPv4, port)];
          }
          rethrow;
        }
      }
      final ipv4 = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
      try {
        // "localhost" can mean ::1, so the server must have that port too.
        return [
          ipv4,
          await HttpServer.bind(InternetAddress.loopbackIPv6, ipv4.port),
        ];
      } on SocketException {
        if (!await _hasIPv6()) return [ipv4];
        await ipv4.close(force: true);
        // Port 0 gave a port that is taken on ::1. Another try gives another.
        return port == 0 ? await _bindPort(0, lan: false) : null;
      }
    } on SocketException {
      return null;
    }
  }

  /// Whether a program already answers on [port] of this computer, or on
  /// one of the [others] addresses. macOS lets a server listen on all
  /// addresses while another one listens on one of them, or the other way
  /// round, and then one of them takes the requests of the other.
  static Future<bool> _isAnswering(
    int port, [
    List<InternetAddress> others = const [],
  ]) async {
    Future<bool> answers(InternetAddress host) async {
      try {
        (await Socket.connect(
          host,
          port,
          timeout: const Duration(milliseconds: 500),
        )).destroy();
        return true;
      } on SocketException {
        // Nobody answers there, or this computer has no IPv6.
        return false;
      }
    }

    final all = [
      InternetAddress.loopbackIPv4,
      InternetAddress.loopbackIPv6,
      ...others,
    ];
    return (await Future.wait(all.map(answers))).contains(true);
  }

  /// Whether this computer can listen on IPv6 at all.
  static Future<bool> _hasIPv6() async {
    try {
      await (await ServerSocket.bind(InternetAddress.loopbackIPv6, 0)).close();
      return true;
    } on SocketException {
      return false;
    }
  }

  static const _keptRequests = 200;

  final List<HttpServer> _servers;
  final void Function(String line) _log;

  /// The network addresses of this computer, with [MockServerSettings.lan].
  List<InternetAddress> _addresses;

  /// The ".local" name of this computer, and when [_addresses] were read.
  final Set<String> _names;
  DateTime _namesRead;

  /// The GraphQL address for phones on the same network. Empty without
  /// [MockServerSettings.lan].
  List<Uri> get networkAddresses => [
    for (final address in _forPhones(_addresses))
      Uri(
        scheme: 'http',
        host: address.address,
        port: port,
        path: _settings.path,
      ),
  ];

  /// Where the control page saves a schema, when the server has none.
  final String? folder;

  /// Writes a schema from the control page to a file and returns its path.
  /// Throws a [MockServerException] when it cannot.
  final String Function(String fileName, String text)? saveSchema;

  final String? Function()? _whyCannotSave;

  /// Why the control page cannot save a schema now, or null when it can.
  String? get whyCannotSave => _api != null
      ? 'The server already uses a schema: ${_settings.schema.join(', ')}. To '
            'use another one, replace that file, or change "schema" in the '
            'settings. The server reloads by itself.'
      : saveSchema == null
      ? 'This server cannot save a schema. Start it with one.'
      : _whyCannotSave?.call();

  /// Why the schema or the settings cannot be used, shown on the control page.
  String? schemaProblem;

  MockServerSettings _settings;
  MockApi? _api;
  MockLink? _link;
  late final File _state;
  bool _isClosed = false;

  /// The failures that are used now.
  final List<MockFailure> failures;

  /// The API, or null while the server waits for a schema.
  MockApi? get api => _api;

  /// The data and the request list, or null while the server waits for a
  /// schema.
  MockLink? get link => _link;

  MockServerSettings get settings => _settings;

  int get port => _servers.first.port;

  /// The address on this computer, without a path.
  Uri get address => Uri(scheme: 'http', host: '127.0.0.1', port: port);

  Uri get graphQLAddress => address.replace(path: _settings.path);

  Uri get controlAddress => address.replace(path: '/control/');

  /// Continues with another schema or other settings. Data that was changed
  /// stays. The port, [MockServerSettings.lan] and the data file need a
  /// restart to change.
  Future<void> useApi(MockApi api) {
    // One after the other: the first one reads the data file.
    final done = _using.then((_) => _use(api));
    _using = done.then((_) {}, onError: (_) {});
    return done;
  }

  Future<void> _using = Future.value();

  Future<void> _use(MockApi api) async {
    final settings = api.settings.server.copyWith(
      port: _settings.port,
      lan: _settings.lan,
      stateFile: _settings.stateFile,
    );
    if (_link case final link?) {
      link
        ..useApi(api)
        ..keepVariables = settings.logVariables;
    } else {
      final link = MockLink(
        api,
        keepVariables: settings.logVariables,
        keepRequests: _keptRequests,
        failures: failures
          ..clear()
          ..addAll(api.settings.failures),
      );
      // The data file is read once the schema is known, so that the types in
      // it are not dropped as unknown. The server only uses the schema when
      // that worked, so that it never saves over a file it could not read.
      if (settings.stateFile case final path?) {
        final file = File(path);
        await _loadState(file, link.store, api);
        _state = file;
      }
      _link = link;
    }
    _api = api;
    _settings = settings;
    schemaProblem = null;
  }

  Future<void> close() async {
    _isClosed = true;
    for (final server in _servers) {
      await server.close(force: true);
    }
    await _saving;
    if (_isDirty || _hasFailed) await _save();
  }

  // --- Data ------------------------------------------------------------------

  bool _isDirty = false;

  /// The last write failed. It is tried again with the next change, or when the
  /// server closes.
  bool _hasFailed = false;
  Future<void>? _saving;

  Future<void> _loadState(File file, MockStore store, MockApi api) async {
    if (file.existsSync()) {
      try {
        store.load(
          jsonDecode(await file.readAsString()),
          api.schema.types.keys.toSet(),
        );
        _log('Loaded ${store.changed.length} changed objects: ${file.path}');
      } on Object catch (e) {
        // Keep the file, because it can hold work of the team.
        final File copy;
        try {
          copy = await file.copy('${file.path}.broken');
        } on FileSystemException catch (e) {
          throw MockServerException(
            'Cannot read ${file.path}, which holds the saved data, and cannot '
            'copy it to ${file.path}.broken: '
            '${e.osError?.message ?? e.message}. The file was not changed. Fix '
            'it or move it away, then start the mock server again.',
          );
        }
        store.clear();
        _log(
          'Cannot read ${file.path}, so the data starts empty. The old file '
          'is in ${copy.path}. Reason: $e',
        );
      }
    }
    store.onChange = () {
      _isDirty = true;
      _planSave();
    };
  }

  /// One write for all changes that come shortly after each other.
  void _planSave() {
    _saving ??=
        Future<void>.delayed(
          const Duration(milliseconds: 300),
          _save,
        ).whenComplete(() {
          _saving = null;
          // A change that came while the file was being written.
          if (_isDirty && !_isClosed) _planSave();
        });
  }

  Future<void> _save() async {
    final file = _state;
    _isDirty = false;
    try {
      final next = File('${file.path}.new');
      final text = jsonEncode(
        _link!.store.toJson(),
        // A number such as 1e400 is read as infinity, which JSON cannot hold.
        // A custom scalar can be an object of the app.
        toEncodable: (value) =>
            value is double ? null : (value as dynamic).toJson(),
      );
      await next.writeAsString(text, flush: true);
      await next.rename(file.path);
      _hasFailed = false;
    } on FileSystemException catch (e) {
      _hasFailed = true;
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
            {
              'message':
                  'Unexpected error in the mock server. Its window shows '
                  'what happened. Restart it if it keeps happening.',
            },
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
      await request.drain<void>();
      request.response.headers.contentType = ContentType.text;
      request.response.write('ok');
      await request.response.close();
      return;
    }
    if (path == _settings.path) {
      await _graphQL(request);
      return;
    }
    if (path == '/' || path == '/control' || path.startsWith('/control/')) {
      await _checkControl(request);
    }
    if (path == '/' || path == '/control') {
      await request.drain<void>();
      await request.response.redirect(Uri(path: '/control/'));
      return;
    }
    if (!path.startsWith('/control/')) {
      throw Refusal(
        404,
        'Nothing is here. GraphQL is at ${_settings.path} and the control '
        'page at /control/.',
      );
    }
    if (path.startsWith('/control/api/')) {
      await _control(request);
      return;
    }
    final file = controlPage[path.substring('/control/'.length)];
    if (file == null) throw const Refusal(404, 'There is no such file.');
    if (request.method != 'GET' && request.method != 'HEAD') {
      throw const Refusal(405, 'Use GET.', {'allow': 'GET, HEAD'});
    }
    await request.drain<void>();
    final (type, text) = file;
    final bytes = utf8.encode(text);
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

  /// The control page can change files, so only this computer may use it,
  /// also with [MockServerSettings.lan].
  Future<void> _checkControl(HttpRequest request) async {
    final open =
        'Open http://127.0.0.1:$port/control/ on the computer that runs the '
        'mock server.';
    final peer = request.connectionInfo?.remoteAddress;
    if (peer == null || !isLoopback(peer)) {
      throw Refusal(
        403,
        '$open The control page does not open with a network address.',
      );
    }
    // Its own check: the names of the emulators and of the network are not
    // needed here, and the computer may ask the network for some of them.
    final name = hostName(request);
    if (name != null &&
        !isLoopbackName(name) &&
        !allowsHost(_settings.allowedHosts, name)) {
      throw Refusal(
        403,
        '$open The control page does not open with the name '
        '"${_refused(name)}". $_allowHint',
      );
    }
    checkOrigin(request);
  }

  /// Refuses names that are not this computer. Without this, a website could
  /// point its own name at this computer and use the server (DNS rebinding).
  Future<void> _checkHost(
    HttpRequest request,
    String Function(String name) message,
  ) async {
    final name = hostName(request);
    if (name == null ||
        isLocalName(name) ||
        allowsHost(_settings.allowedHosts, name)) {
      return;
    }
    if (_settings.lan && await _isNetworkName(name)) return;
    throw Refusal(403, message(_refused(name)));
  }

  /// Logs a refused host name, and returns it as harmless text.
  String _refused(String name) {
    final shown = _shown(name);
    _log(
      'Refused a request for the name "$shown". Use 127.0.0.1 or localhost, '
      'or --allow-host for a name of your own that points to this computer.',
    );
    return shown;
  }

  /// Whether [name] is this computer on the network. When it is not, the
  /// addresses are read again, at most every few seconds, so that a new
  /// address works without a restart.
  Future<bool> _isNetworkName(String name) async {
    // IPv6 addresses have more than one spelling.
    final address = InternetAddress.tryParse(name);
    bool isKnown() =>
        address == null ? _names.contains(name) : _addresses.contains(address);
    if (isKnown()) return true;
    final now = DateTime.now();
    if (now.difference(_namesRead) < const Duration(seconds: 5)) return false;
    _namesRead = now;
    _addresses = await _readAddresses();
    return isKnown();
  }

  static const _allowHint =
      'If the name is your own and points to this computer, start the mock '
      'server with --allow-host and the name.';

  /// [text] from outside, as harmless characters for messages and the log.
  static String _shown(String text) {
    final shown = text.replaceAll(RegExp(r'[^!-~]'), '?');
    return shown.length > 100 ? shown.substring(0, 100) : shown;
  }

  Future<void> _control(HttpRequest request) async {
    final body = request.method == 'GET'
        ? const <String, Object?>{}
        : await _json(request);
    if (request.method == 'GET') await request.drain<void>();
    final result = await ControlApi(this).run(
      request.method,
      request.uri.path.substring('/control/api/'.length),
      _query(request),
      body,
    );
    await _send(request, 200, result);
  }

  Future<void> _graphQL(HttpRequest request) async {
    _checkWebsite(request);
    final headers = _corsHeaders(request);
    try {
      await _checkHost(request, (name) {
        final path = _settings.path;
        final phone = _settings.lan
            ? 'On a phone, use an address that the mock server shows when it '
                  'starts.'
            : 'For a phone, start the mock server with --lan.';
        return 'The mock server does not answer to the name "$name". On this '
            'computer, use http://127.0.0.1:$port$path or '
            'http://localhost:$port$path, and in the Android emulator '
            'http://10.0.2.2:$port$path. $phone $_allowHint';
      });
      await _answer(request, headers);
    } on Refusal catch (e) {
      // Websites can only read the reason with these headers.
      throw Refusal(e.status, e.message, {...headers, ...e.headers});
    }
  }

  Future<void> _answer(
    HttpRequest request,
    Map<String, String> headers,
  ) async {
    if (request.method == 'OPTIONS') {
      await request.drain<void>();
      headers.forEach(request.response.headers.set);
      request.response.statusCode = 204;
      await request.response.close();
      return;
    }
    final api = _api;
    final link = _link;
    if (api == null || link == null) {
      throw Refusal(
        503,
        'There is no schema yet. '
        '${whyCannotSave ?? 'Open $controlAddress to add one.'}',
      );
    }
    final Map<String, Object?> body;
    switch (request.method) {
      case 'POST' when _isForm(request):
        body = await _form(request);
      case 'POST':
        body = await _json(request);
      case 'GET':
        await request.drain<void>();
        final query = _query(request);
        final variables = query['variables'] ?? '';
        body = {
          ...query,
          'variables': variables.isEmpty
              ? null
              : _decode(variables, 'variables'),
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
    final reply = await link.answer(
      api.read(query),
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
      utf8.encode(encodeResult(reply.result).$1),
      headers: headers,
      type: wantsNewType
          ? 'application/graphql-response+json; charset=utf-8'
          : 'application/json; charset=utf-8',
    );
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

  /// The websites that may use the GraphQL address.
  List<String> get _origins => [
    ...localOrigins,
    ..._settings.origins,
    ...{
      for (final address in _addresses)
        address.type == InternetAddressType.IPv6
            ? '[${address.address}]'
            : address.address,
    },
  ];

  /// Refuses websites that are not in "origins". Refusing to share the answer
  /// is not enough: a browser sends forms and plain text to any website
  /// without asking it first, and the server would still do the work.
  void _checkWebsite(HttpRequest request) {
    final allowed = _origins;
    final origin = request.headers.value('origin');
    final isRefused = origin == null
        // Requests for images and scripts have no Origin.
        ? request.headers.value('sec-fetch-site') == 'cross-site' &&
              !allowed.contains('*')
        : !allowsOrigin(allowed, origin) && !isOwn(origin, request);
    if (!isRefused) return;
    _log(
      'Refused a request from ${origin == null ? 'a website' : _shown(origin)}. '
      'Add it to "origins" under "server" in the settings to allow it.',
    );
    throw const Refusal(
      403,
      'This website may not use the mock server. Add its address to "origins" '
      'under "server" in the settings.',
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
    if (origin == null || isOwn(origin, request)) return const {};
    final isOpen = _settings.origins.contains('*');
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
    await _read(request).forEach(bytes.add);
    return _operation(bytes.takeBytes());
  }

  /// The body, up to [MockLimits.requestBytes]. A larger body is still read
  /// to its end, because a client that is still sending does not see the
  /// answer.
  Stream<List<int>> _read(HttpRequest request) async* {
    final limit = (_api?.settings.limits ?? const MockLimits()).requestBytes;
    final tooLarge = Refusal(
      413,
      'The request is larger than $limit bytes. If it must be this large, '
      'raise "requestBytes" under "limits" in the settings.',
    );
    if (request.contentLength > limit) throw tooLarge;
    var length = 0;
    await for (final chunk in request) {
      length += chunk.length;
      if (length <= limit) yield chunk;
    }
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
    final reader = MultipartReader(_read(request), boundary);
    Map<String, Object?>? operation;
    Map<String, List<String>>? places;
    final files = <String, MockFile>{};

    Future<Uint8List> text() async {
      final bytes = BytesBuilder();
      await reader.read(bytes.add);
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

  static Object? _decode(String text, String what) {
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
    final bytes = body is List<int> ? body : utf8.encode(jsonEncode(body));
    final response = request.response..statusCode = status;
    headers.forEach(response.headers.set);
    response.headers
      ..set('content-type', type)
      ..set('cache-control', 'no-store')
      ..set('x-content-type-options', 'nosniff')
      ..contentLength = bytes.length;
    response.add(bytes);
    await response.close();
  }
}
