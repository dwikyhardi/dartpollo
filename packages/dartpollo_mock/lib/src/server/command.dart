import 'dart:async';
import 'dart:io';

import 'package:args/args.dart';
import 'package:yaml/yaml.dart';

import '../api.dart';
import '../data/mutations.dart';
import '../engine/schema.dart';
import '../settings.dart';
import '../settings_check.dart' show allowedHostProblem, originProblem;
import '../version.dart';
import 'mock_server.dart';
import 'starter.dart';

const _defaultSettings = 'dartpollo_mock.yaml';

/// Schema files that are found without being named, in this order.
const _schemaFiles = [
  'schema.graphql',
  'schema.graphqls',
  'schema.json',
  'introspection.json',
];

const _usage =
    '''
A fake GraphQL API with realistic data, made from your schema. It is a tool
for this computer: never put it on the internet.

Usage:
  dartpollo_mock [options] [<schema>...]   start the server
  dartpollo_mock init <schema>...          write a starter $_defaultSettings

<schema> is one or more SDL files, or one introspection JSON file. Without one,
the server uses "schema" of $_defaultSettings, the schema of a dartpollo
project in build.yaml, or schema.graphql, schema.graphqls, schema.json or
introspection.json in this folder. Without any, it starts when it runs in a
terminal, and the control page asks for a schema. A schema that is named here
or in DARTPOLLO_MOCK_SCHEMA must work, also in a terminal.
''';

final ArgParser _options = ArgParser()
  ..addOption(
    'settings',
    abbr: 's',
    help: 'The settings file. Defaults to $_defaultSettings if it exists.',
    valueHelp: 'file',
  )
  ..addOption(
    'port',
    abbr: 'p',
    help: 'Defaults to 4000, or the next free one. 0 picks any free one.',
    valueHelp: 'number',
  )
  ..addFlag(
    'lan',
    help:
        'Lets phones on the same Wi-Fi reach the server. Anyone on this '
        'network can, so never use it on a public network.',
    negatable: false,
  )
  ..addMultiOption(
    'allow-host',
    help:
        'Also answers to this host name, such as a name in /etc/hosts. Only '
        'for names that this computer answers itself. ".shop.test" also allows '
        'every name under it. Repeat it for more names.',
    valueHelp: 'name',
    splitCommas: false,
  )
  ..addFlag(
    'open',
    help:
        'Opens the control page in the browser. Never happens in CI or when '
        'the output is not a terminal.',
    defaultsTo: true,
  )
  ..addOption('seed', help: 'Gives other data.', valueHelp: 'number')
  ..addFlag('force', help: 'With init: replace the file.', negatable: false)
  ..addFlag('version', negatable: false)
  ..addFlag('help', abbr: 'h', negatable: false);

/// A command that cannot run, with a message for the developer.
class _Stop implements Exception {
  const _Stop(this.message);

  final String message;
}

/// Runs the command line. Returns the exit code, after the server stopped.
///
/// [interactive] is whether a person watches the output. Then the browser
/// opens, and the server waits for a schema when it has none instead of
/// stopping. It defaults to true when the output is a terminal and `CI` is
/// not set, and to false when [out] is given.
///
/// [folder] is where the settings and the schema are looked for, and where
/// the control page saves a schema. It defaults to the current folder.
Future<int> runCommand(
  List<String> arguments, {
  Map<String, String>? environment,
  void Function(String line)? out,
  Future<void>? stop,
  void Function(MockServer server)? onStart,
  bool? interactive,
  String? folder,
}) async {
  // ignore: omit_local_variable_types, it would be a plain Function
  final void Function(String line) print = out ?? stdout.writeln;
  try {
    final args = _options.parse(arguments);
    if (args.flag('help')) {
      print('$_usage\nOptions:\n${_options.usage}');
      return 0;
    }
    if (args.flag('version')) {
      print('dartpollo_mock $packageVersion');
      return 0;
    }
    final env = environment ?? Platform.environment;
    final rest = args.rest;
    if (rest.firstOrNull == 'init') {
      _writeStarter(args, env, rest.sublist(1), print);
      return 0;
    }
    final command = _Command(
      args,
      env,
      print,
      folder: folder ?? (out == null ? _workFolder(env) : '.'),
      interactive:
          interactive ??
          (out == null &&
              stdioType(stdout) == StdioType.terminal &&
              env['CI'] == null),
    );
    await command.run(stop, onStart);
    return 0;
  } on FormatException catch (e) {
    print('${e.message}\n\n$_usage\nOptions:\n${_options.usage}');
    return 64;
  } on _Stop catch (e) {
    print(e.message);
    return 1;
  } on MockServerException catch (e) {
    print(e.message);
    return 1;
  }
}

/// The current folder. A double-click on macOS starts the downloaded
/// executable in the home folder, and then the folder of the executable is
/// meant, where the schema is.
String _workFolder(Map<String, String> env) {
  final executable = File(Platform.resolvedExecutable);
  final home = env['HOME'] ?? env['USERPROFILE'];
  try {
    if (home != null &&
        executable.uri.pathSegments.last.startsWith('dartpollo_mock') &&
        FileSystemEntity.identicalSync(home, Directory.current.path)) {
      return executable.parent.path;
    }
  } on FileSystemException {
    // The current folder then.
  }
  return '.';
}

void _writeStarter(
  ArgResults args,
  Map<String, String> env,
  List<String> schemas,
  void Function(String line) print,
) {
  if (schemas.isEmpty) {
    throw const _Stop(
      'Which schema? Run "dartpollo_mock init schema.graphql".',
    );
  }
  final chosen = env['DARTPOLLO_MOCK_SETTINGS']?.trim();
  final file = File(
    args.option('settings') ??
        (chosen == null || chosen.isEmpty ? _defaultSettings : chosen),
  );
  if (file.existsSync() && !args.flag('force')) {
    throw _Stop('${file.path} already exists. Replace it with --force.');
  }
  final MockApi api;
  try {
    api = MockApi.fromSchema(_readSchema(schemas));
  } on SchemaException catch (e) {
    throw _Stop(e.message);
  }
  final folder = file.parent.absolute.uri;
  final text = starterYaml(api, [
    for (final path in schemas) _relative(File(path).absolute.uri, folder),
  ]);
  try {
    file.writeAsStringSync(text);
  } on FileSystemException catch (e) {
    throw _Stop(
      'Cannot write ${file.path}: ${e.osError?.message ?? e.message}.',
    );
  }
  print(
    'Wrote ${file.path}. Start the server with "dartpollo_mock'
    '${file.path == _defaultSettings ? '' : ' --settings ${file.path}'}".',
  );
}

/// The path of [file] as seen from [folder], which the settings file uses.
String _relative(Uri file, Uri folder) {
  final target = file.normalizePath().toFilePath();
  final base = folder.normalizePath().toFilePath();
  return target.startsWith(base) ? target.substring(base.length) : target;
}

Schema _readSchema(List<String> paths) {
  final sources = <String, String>{};
  for (final path in paths) {
    try {
      sources[path] = File(path).readAsStringSync();
    } on FileSystemException catch (e) {
      throw SchemaException(
        'Cannot read the schema $path: ${e.osError?.message ?? e.message}.',
      );
    }
  }
  return Schema.parseAll(sources);
}

/// Finds the schema of a dartpollo project: the first `schema` under
/// `schema_mapping` of the dartpollo builder in [file].
String? _schemaInBuildYaml(File file) {
  if (!file.existsSync()) return null;
  try {
    final yaml = loadYaml(file.readAsStringSync());
    final targets = yaml is Map ? yaml['targets'] : null;
    if (targets is! Map) return null;
    for (final target in targets.values) {
      final builders = target is Map ? target['builders'] : null;
      final builder = builders is Map
          ? builders['dartpollo_generator|dartpollo']
          : null;
      final options = builder is Map ? builder['options'] : null;
      final mapping = options is Map ? options['schema_mapping'] : null;
      for (final entry in mapping is List ? mapping : const []) {
        final schema = entry is Map ? entry['schema'] : null;
        if (schema is String && schema.trim().isNotEmpty) return schema.trim();
      }
    }
  } on YamlException {
    // Not a dartpollo project then.
  } on FileSystemException {
    // The same.
  }
  return null;
}

/// No schema was named or found.
class _NoSchema extends _Stop {
  const _NoSchema(super.message);
}

/// The running server, with everything that depends on files.
class _Command {
  _Command(
    this.args,
    this.env,
    this.print, {
    required this.folder,
    required this.interactive,
  });

  static const _interval = Duration(milliseconds: 500);

  final ArgResults args;
  final Map<String, String> env;
  final void Function(String line) print;

  /// Where the settings and the schema are looked for.
  final String folder;

  /// Whether a person watches the output.
  final bool interactive;

  /// [name] in [folder].
  String _in(String name) => folder == '.' || File(name).isAbsolute
      ? name
      : '$folder${Platform.pathSeparator}$name';

  /// The files that were read last, with their time and size.
  Map<String, String> _files = {};

  /// The server settings of the last try, also when the schema failed.
  MockServerSettings _server = const MockServerSettings();

  /// Whether the schema is found by its file name, so that the control page
  /// may add one.
  bool _isSearched = false;

  String? _option(String name) =>
      args.option(name) ?? _env(name.toUpperCase().replaceAll('-', '_'));

  String? _env(String name) {
    final value = env['DARTPOLLO_MOCK_$name']?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  bool? _flag(String name) => switch (_env(name)?.toLowerCase()) {
    null => null,
    '0' || 'false' || 'no' => false,
    '1' || 'true' || 'yes' => true,
    final other => throw _Stop(
      'DARTPOLLO_MOCK_$name must be true or false, not "$other".',
    ),
  };

  List<String>? _list(String name) => _env(name)
      ?.split(',')
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty)
      .toList();

  /// The names of --allow-host, else of DARTPOLLO_MOCK_ALLOW_HOSTS. Empty
  /// names are kept, so that they are refused.
  List<String>? get _allowedHosts {
    final given = args.multiOption('allow-host');
    if (given.isNotEmpty) return given;
    return _env('ALLOW_HOSTS')?.split(',').map((name) => name.trim()).toList();
  }

  int? _number(String name) {
    final text = _option(name);
    if (text == null) return null;
    return int.tryParse(text) ??
        (throw _Stop('"$name" must be a whole number, not "$text".'));
  }

  /// Schema files given on the command line or in the environment.
  List<String>? get _given =>
      args.rest.isNotEmpty ? args.rest : _list('SCHEMA');

  File get _settingsFile => File(_option('settings') ?? _in(_defaultSettings));

  static String _stamp(String path) {
    final stat = FileStat.statSync(path);
    return stat.type == FileSystemEntityType.notFound
        ? 'missing'
        : '${stat.modified.microsecondsSinceEpoch}/${stat.size}';
  }

  Map<String, String> _stampAll(Iterable<String> paths) => {
    for (final path in paths) path: _stamp(path),
  };

  MockServerSettings _withOptions(
    MockServerSettings server,
    List<String> schemas,
    String Function(String path) fromSettings,
  ) {
    final stateFile = server.stateFile;
    return server.copyWith(
      schema: schemas,
      port: _number('port'),
      lan: args.flag('lan') ? true : _flag('LAN'),
      origins: _list('ORIGINS'),
      allowedHosts: _allowedHosts,
      stateFile:
          _env('STATE_FILE') ??
          (stateFile == null ? null : fromSettings(stateFile)),
    );
  }

  /// Reads the settings and the schema again.
  ///
  /// Throws a [_Stop] with every problem, after remembering which files to
  /// watch for the next try.
  MockApi _read() {
    final file = _settingsFile;
    final isChosen = _option('settings') != null;
    _files = _stampAll([file.path]);
    _server = _withOptions(const MockServerSettings(), const [], (p) => p);
    _isSearched = false;
    _saved = null;
    var settings = const MockSettings();
    if (file.existsSync()) {
      try {
        settings = MockSettings.fromYaml(
          file.readAsStringSync(),
          name: file.path,
        );
      } on MockSettingsException catch (e) {
        throw _Stop(e.problems.join('\n'));
      } on FileSystemException catch (e) {
        throw _Stop('Cannot read ${file.path}: ${e.message}.');
      }
    } else if (isChosen) {
      throw _Stop('There is no settings file ${file.path}.');
    }

    final settingsFolder = file.parent.path;
    String fromSettings(String path) =>
        settingsFolder == '.' || File(path).isAbsolute
        ? path
        : '$settingsFolder${Platform.pathSeparator}$path';
    final server = settings.server;
    _server = _withOptions(server, const [], fromSettings);
    final given = _given;
    final buildYaml = _in('build.yaml');
    final fromBuild = _schemaInBuildYaml(File(buildYaml));
    final searched = _schemaFiles.map(_in);
    final schemas =
        given ??
        (server.schema.isNotEmpty
            ? [...server.schema.map(fromSettings)]
            : fromBuild != null
            ? [_in(fromBuild)]
            : searched.where((p) => File(p).existsSync()).take(1).toList());
    _isSearched = given == null && server.schema.isEmpty && fromBuild == null;
    _files = _stampAll([
      file.path,
      buildYaml,
      if (_isSearched) ...searched else ...schemas,
    ]);
    if (schemas.isEmpty) {
      throw const _NoSchema(
        'Which schema? Put schema.graphql in this folder, run '
        '"dartpollo_mock schema.graphql", or set "schema" in '
        '$_defaultSettings. "dartpollo_mock --help" shows more.',
      );
    }
    _server = _withOptions(server, schemas, fromSettings);
    settings = settings.copyWith(seed: _number('seed'), server: _server);
    try {
      return MockApi.fromSchema(_readSchema(schemas), settings: settings);
    } on SchemaException catch (e) {
      throw _Stop(e.message);
    } on MockSettingsException catch (e) {
      throw _Stop(e.problems.join('\n'));
    }
  }

  /// Checks the command options and environment variables before anything
  /// starts. Their mistakes stop the command in every mode: only the
  /// settings file and the schema may make the server wait.
  void _checkOptions() {
    if (_number('port') case final port? when port < 0 || port > 65535) {
      throw const _Stop('"port" must be from 0 to 65535.');
    }
    _number('seed');
    _flag('LAN');
    _flag('OPEN');
    final problems = [
      for (final name in _allowedHosts ?? const <String>[])
        ?allowedHostProblem(name),
      for (final origin in _list('ORIGINS') ?? const <String>[])
        ?originProblem(origin),
    ];
    if (problems.isNotEmpty) throw _Stop(problems.join('\n'));
    if (_option('settings') != null && !_settingsFile.existsSync()) {
      throw _Stop('There is no settings file ${_settingsFile.path}.');
    }
  }

  /// Whether to wait for a schema instead of stopping: a person started the
  /// server without naming one.
  bool get _mayWait => interactive && _given == null;

  Future<void> run(
    Future<void>? stop,
    void Function(MockServer server)? onStart,
  ) async {
    _checkOptions();
    MockApi? api;
    String? problem;
    try {
      api = _read();
    } on _Stop catch (e) {
      if (!_mayWait) rethrow;
      problem = e is _NoSchema ? null : e.message;
      _lastProblem = e.message;
    }
    void log(String line) => print('${_clock()}  $line');
    final server =
        api != null
              ? await MockServer.start(api, log: log)
              : await MockServer.startWithoutSchema(
                  _server,
                  folder: File(_in(_defaultSettings)).absolute.parent.path,
                  saveSchema: _saveSchema,
                  whyCannotSave: _whyCannotSave,
                  log: log,
                )
          ..schemaProblem = problem;
    _describe(server);
    onStart?.call(server);

    final done = Completer<void>();
    final timer = Timer.periodic(_interval, (_) => _reload(server));
    final signals = [
      for (final signal in [
        ProcessSignal.sigint,
        if (!Platform.isWindows) ProcessSignal.sigterm,
      ])
        signal.watch().listen((_) {
          if (!done.isCompleted) done.complete();
        }),
    ];
    // Not awaited: a browser that never answers must not stop the reloads.
    final open = args.wasParsed('open')
        ? args.flag('open')
        : _flag('OPEN') ?? true;
    if (interactive && open) {
      unawaited(_openBrowser(server.controlAddress));
    }
    unawaited(
      stop?.then((_) {
        if (!done.isCompleted) done.complete();
      }),
    );
    await done.future;
    timer.cancel();
    for (final signal in signals) {
      await signal.cancel();
    }
    await server.close();
  }

  /// Why the control page cannot save a schema in this folder, or null when
  /// it can: the server would not use the file.
  String? _whyCannotSave() {
    if (!_isSearched) {
      final schema = [for (final path in _server.schema) File(path).absolute];
      if (schema.isEmpty) {
        return 'Fix ${_settingsFile.absolute.path} first. Then add the schema.';
      }
      final missing = schema.where((file) => !file.existsSync());
      return missing.isEmpty
          ? '${schema.map((file) => file.path).join(', ')} is the schema that '
                '$_defaultSettings or build.yaml names. Fix the mistake, and '
                'the server uses it by itself.'
          : 'The schema must be ${missing.map((file) => file.path).join(', ')}, '
                'as $_defaultSettings or build.yaml says. Put the file there, '
                'and the server uses it.';
    }
    for (final name in _schemaFiles) {
      final file = File(_in(name)).absolute;
      // The server uses a file that was just saved at the next reload.
      if (file.path == _saved) continue;
      if (file.existsSync()) {
        return '${file.path} is the schema the server uses. Fix the mistake, '
            'and the server uses it by itself. To add another schema instead, '
            'move that file away.';
      }
      if (FileSystemEntity.typeSync(file.path, followLinks: false) !=
          FileSystemEntityType.notFound) {
        return FileSystemEntity.typeSync(file.path) ==
                FileSystemEntityType.notFound
            ? '${file.path} is a link to a file that is not there. Remove '
                  'it, and add the schema again.'
            : '${file.path} is not a schema file. Remove it, and add the '
                  'schema again.';
      }
    }
    return null;
  }

  /// The schema that the control page saved, until the next reload.
  String? _saved;

  /// Saves a schema from the control page in this folder.
  String _saveSchema(String fileName, String text) {
    if (_whyCannotSave() case final reason?) {
      throw MockServerException(reason);
    }
    final file = File(_in(fileName)).absolute;
    try {
      // Never through a link, which can point out of the folder.
      file.createSync(exclusive: true);
    } on FileSystemException {
      final type = FileSystemEntity.typeSync(file.path, followLinks: false);
      if (type == FileSystemEntityType.notFound) rethrow;
      throw MockServerException(
        '${file.path} already exists, so it was not replaced. Fix that file, '
        'or move it away and add the schema again.',
      );
    }
    file.writeAsStringSync(text);
    _saved = file.path;
    print('${_clock()}  Saved the schema from the control page: ${file.path}');
    return file.path;
  }

  /// Opens [address] in the browser. A failure only prints the address.
  Future<void> _openBrowser(Uri address) async {
    final url = '$address';
    final (command, arguments) = Platform.isMacOS
        ? ('open', [url])
        : Platform.isWindows
        ? ('rundll32', ['url.dll,FileProtocolHandler', url])
        : ('xdg-open', [url]);
    try {
      // Since Dart 3.14, Process.run finds a command in the PATH of this
      // process, not of [env]. The shell uses the PATH of [env].
      final result = await Process.run(
        command,
        arguments,
        environment: env,
        runInShell: !Platform.isWindows,
      );
      if (result.exitCode == 0) return;
    } on Object {
      // Printed below.
    }
    print('Open $url in your browser.');
  }

  Map<String, String>? _changing;
  String? _lastProblem;

  Future<void> _reload(MockServer server) async {
    final now = _stampAll(_files.keys);
    if (_same(now, _files)) return;
    // Wait until a file that is being written stays the same.
    if (!_same(now, _changing)) {
      _changing = now;
      return;
    }
    _changing = null;
    final hadSchema = server.api != null;
    try {
      final api = _read();
      final before = server.settings;
      try {
        await server.useApi(api);
      } on MockServerException catch (e) {
        throw _Stop(e.message);
      }
      final after = api.settings.server;
      _lastProblem = null;
      print(
        hadSchema
            ? '${_clock()}  Reloaded the schema and settings.'
            : '${_clock()}  Now using the schema ${after.schema.join(', ')}. '
                  'GraphQL is at ${server.graphQLAddress}',
      );
      // The first schema also brings the first data file.
      final isFirstFile = !hadSchema && before.stateFile == null;
      // Port 0 means any free port, and the server has one.
      if ((after.port != null &&
              after.port != 0 &&
              after.port != server.port) ||
          after.lan != before.lan ||
          (after.stateFile != before.stateFile && !isFirstFile)) {
        print(
          'Restart the server to use the new "port", "lan" or "stateFile".',
        );
      }
      _warnings(api);
    } on _Stop catch (e) {
      if (!hadSchema) {
        server.schemaProblem = e is _NoSchema ? null : e.message;
        if (e.message != _lastProblem && e is! _NoSchema) {
          print('${_clock()}  The schema cannot be used yet:\n${e.message}');
        }
        _lastProblem = e.message;
        return;
      }
      server.schemaProblem = e.message;
      print(
        '${_clock()}  Not reloaded, the last working version keeps running:\n'
        '${e.message}',
      );
    }
  }

  static bool _same(Map<String, String> a, Map<String, String>? b) =>
      b != null &&
      a.length == b.length &&
      a.entries.every((entry) => b[entry.key] == entry.value);

  static String _clock() => DateTime.now().toIso8601String().substring(11, 19);

  void _describe(MockServer server) {
    final settings = server.settings;
    final file = _settingsFile;
    print(
      '''
dartpollo_mock $packageVersion

  GraphQL           ${server.graphQLAddress}
  Control page      ${server.controlAddress}
  Android emulator  http://10.0.2.2:${server.port}${settings.path}''',
    );
    for (final address in server.networkAddresses) {
      print('  Phone on Wi-Fi    $address');
    }
    if (server.api == null) {
      print(
        '  Schema            ${server.whyCannotSave ?? 'none yet. Open the '
                'control page to add one, or put schema.graphql in '
                '${server.folder}'}',
      );
    } else {
      print('  Schema            ${settings.schema.join(', ')}');
      print(
        '  Settings          ${file.existsSync() ? file.path : 'none, "dartpollo_mock init ${settings.schema.first}" writes a file'}',
      );
    }
    if (settings.stateFile case final path?) {
      print('  Data file         $path');
    }
    if (settings.port == null && server.port != 4000) {
      print('\nPort 4000 is in use, so the server uses ${server.port}.');
    }
    if (settings.lan) {
      print(
        '\nAnyone on this network can reach it. Never put it on the internet.',
      );
    }
    if (server.schemaProblem case final problem?) {
      print('\nThe schema cannot be used yet:\n$problem');
    }
    if (server.api case final api?) _warnings(api);
    print('\nPress Ctrl+C to stop.\n');
  }

  static const _maxLines = 20;

  void _warnings(MockApi api) {
    final plans = api.mutationPlans.values;
    void list(String title, Iterable<MutationPlan> plans) {
      if (plans.isEmpty) return;
      print('\n$title');
      final shown = plans.take(_maxLines).toList();
      final width = shown.fold(0, (w, p) {
        final length = p.field.name.length;
        return length > w ? length : w;
      });
      for (final plan in shown) {
        print('  ${plan.field.name.padRight(width)}  ${plan.description}');
      }
      if (plans.length > _maxLines) {
        print(
          '  and ${plans.length - _maxLines} more, see the control page',
        );
      }
    }

    if (api.settings.remember) {
      list(
        'Mutations that change the data:',
        plans.where((plan) => plan.isRecognised),
      );
      list(
        'Not recognised. These answer, but change nothing. Describe them under '
        '"mutations" in the settings:',
        plans.where((plan) => !plan.isRecognised),
      );
    }
    final scalars = api.scalarsWithoutRule;
    if (scalars.isNotEmpty) {
      print(
        '\nCustom scalars without a rule: ${scalars.join(', ')}. Fields of '
        'these types return an error.\nAdd a rule to the settings, such as:\n\n'
        'scalars:\n  ${scalars.first}: {\$pattern: "????-####"}',
      );
    }
  }
}
