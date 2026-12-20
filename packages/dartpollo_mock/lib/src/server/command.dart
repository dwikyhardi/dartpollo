import 'dart:async';
import 'dart:io';

import 'package:args/args.dart';

import '../api.dart';
import '../data/mutations.dart';
import '../engine/schema.dart';
import '../settings.dart';
import '../version.dart';
import 'guard.dart';
import 'mock_server.dart';
import 'starter.dart';

const _defaultSettings = 'dartpollo_mock.yaml';

const _usage =
    '''
A fake GraphQL API with realistic data, made from your schema.

Usage:
  dartpollo_mock [options] <schema>...   start the server
  dartpollo_mock init <schema>...        write a starter $_defaultSettings

<schema> is one or more SDL files, or one introspection JSON file. It can also
be set in the settings file.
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
    help: 'Defaults to 4000. 0 picks a free one.',
    valueHelp: 'number',
  )
  ..addOption(
    'host',
    help: 'The address to listen on. Defaults to 127.0.0.1.',
    valueHelp: 'address',
  )
  ..addOption('seed', help: 'Gives other data.', valueHelp: 'number')
  ..addFlag(
    'demo',
    help: 'Visitors cannot change settings and have separate data.',
    negatable: false,
  )
  ..addFlag('force', help: 'With init: replace the file.', negatable: false)
  ..addFlag('version', negatable: false)
  ..addFlag('help', abbr: 'h', negatable: false);

/// A command that cannot run, with a message for the developer.
class _Stop implements Exception {
  const _Stop(this.message);

  final String message;
}

/// Runs the command line. Returns the exit code, after the server stopped.
Future<int> runCommand(
  List<String> arguments, {
  Map<String, String>? environment,
  void Function(String line)? out,
  Future<void>? stop,
  void Function(MockServer server)? onStart,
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
    if (rest.firstOrNull == 'health') return await _health(args, env);
    if (rest.firstOrNull == 'init') {
      _writeStarter(args, env, rest.sublist(1), print);
      return 0;
    }
    final command = _Command(args, env, print);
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

/// Used by the health check of the container image.
Future<int> _health(ArgResults args, Map<String, String> env) async {
  final port = args.option('port') ?? env['DARTPOLLO_MOCK_PORT'] ?? '4000';
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
  try {
    final request = await client.getUrl(
      Uri.parse('http://127.0.0.1:$port/healthz'),
    );
    return (await request.close()).statusCode == 200 ? 0 : 1;
  } on Exception {
    return 1;
  } finally {
    client.close(force: true);
  }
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
  final file = File(args.option('settings') ?? _defaultSettings);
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
  file.writeAsStringSync(
    starterYaml(api, [
      for (final path in schemas) _relative(File(path).absolute.uri, folder),
    ]),
  );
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

/// The running server, with everything that depends on files.
class _Command {
  _Command(this.args, this.env, this.print);

  static const _interval = Duration(milliseconds: 500);

  final ArgResults args;
  final Map<String, String> env;
  final void Function(String line) print;

  /// The files that were read last, with their time and size.
  Map<String, String> _files = {};

  String? _option(String name) =>
      args.option(name) ?? _env(name.toUpperCase().replaceAll('-', '_'));

  String? _env(String name) {
    final value = env['DARTPOLLO_MOCK_$name']?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  bool _flag(String name) => switch (_env(name)?.toLowerCase()) {
    null || '0' || 'false' || 'no' => false,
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

  int? _number(String name) {
    final text = _option(name);
    if (text == null) return null;
    return int.tryParse(text) ??
        (throw _Stop('"$name" must be a whole number, not "$text".'));
  }

  File get _settingsFile => File(_option('settings') ?? _defaultSettings);

  static String _stamp(String path) {
    final stat = FileStat.statSync(path);
    return stat.type == FileSystemEntityType.notFound
        ? 'missing'
        : '${stat.modified.microsecondsSinceEpoch}/${stat.size}';
  }

  Map<String, String> _stampAll(Iterable<String> paths) => {
    for (final path in paths) path: _stamp(path),
  };

  /// Reads the settings and the schema again.
  ///
  /// Throws a [_Stop] with every problem, after remembering which files to
  /// watch for the next try.
  MockApi _read() {
    final file = _settingsFile;
    final isChosen = _option('settings') != null;
    _files = _stampAll([file.path]);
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

    final folder = file.parent.path;
    String fromSettings(String path) => folder == '.' || File(path).isAbsolute
        ? path
        : '$folder${Platform.pathSeparator}$path';
    final given = args.rest.isNotEmpty ? args.rest : _list('SCHEMA');
    final server = settings.server;
    final schemas = given ?? [...server.schema.map(fromSettings)];
    if (schemas.isEmpty) {
      throw const _Stop(
        'Which schema? Run "dartpollo_mock schema.graphql", or set "schema" in '
        '$_defaultSettings. "dartpollo_mock --help" shows more.',
      );
    }
    _files = _stampAll([file.path, ...schemas]);
    final tokenFile = server.tokenFile;
    final stateFile = server.stateFile;
    settings = settings.copyWith(
      seed: _number('seed'),
      server: server.copyWith(
        schema: schemas,
        host: _option('host'),
        port: _number('port'),
        origins: _list('ORIGINS'),
        hosts: _list('HOSTS'),
        tokenFile:
            _env('TOKEN_FILE') ??
            (tokenFile == null ? null : fromSettings(tokenFile)),
        stateFile:
            _env('STATE_FILE') ??
            (stateFile == null ? null : fromSettings(stateFile)),
        demo: args.flag('demo') || _flag('DEMO') ? true : null,
        trustProxy: _flag('TRUST_PROXY') ? true : null,
      ),
    );
    try {
      return MockApi.fromSchema(_readSchema(schemas), settings: settings);
    } on SchemaException catch (e) {
      throw _Stop(e.message);
    } on MockSettingsException catch (e) {
      throw _Stop(e.problems.join('\n'));
    }
  }

  String? _token(MockServerSettings settings) {
    final token = _env('TOKEN');
    if (token != null) return token;
    final path = settings.tokenFile;
    if (path == null) return null;
    try {
      final text = File(path).readAsStringSync().trim();
      if (text.isEmpty) throw _Stop('The password file $path is empty.');
      return text;
    } on FileSystemException catch (e) {
      throw _Stop('Cannot read the password file $path: ${e.message}.');
    }
  }

  Future<void> run(
    Future<void>? stop,
    void Function(MockServer server)? onStart,
  ) async {
    final api = _read();
    final token = _token(api.settings.server);
    final server = await MockServer.start(
      api,
      token: token,
      log: (line) => print('${_clock()}  $line'),
    );
    _describe(server, hasToken: token != null);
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

  Map<String, String>? _changing;

  void _reload(MockServer server) {
    final now = _stampAll(_files.keys);
    if (_same(now, _files)) return;
    // Wait until a file that is being written stays the same.
    if (!_same(now, _changing)) {
      _changing = now;
      return;
    }
    _changing = null;
    try {
      final api = _read();
      final before = server.api.settings.server;
      server.useApi(api);
      final after = api.settings.server;
      print('${_clock()}  Reloaded the schema and settings.');
      if (after.host != before.host ||
          after.port != before.port ||
          after.demo != before.demo ||
          after.stateFile != before.stateFile) {
        print(
          'Restart the server to use the new "host", "port", "demo" or '
          '"stateFile".',
        );
      }
      _warnings(api);
    } on _Stop catch (e) {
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

  void _describe(MockServer server, {required bool hasToken}) {
    final settings = server.api.settings.server;
    final file = _settingsFile;
    final isLocal = Guard.isLocal(settings.host);
    print(
      '''
dartpollo_mock $packageVersion

  GraphQL           ${server.graphQLAddress}
  Control page      ${server.address.replace(path: '/control/')}${hasToken ? '  (needs the password)' : ''}
  Android emulator  http://10.0.2.2:${server.port}${settings.path}
  Schema            ${settings.schema.join(', ')}
  Settings          ${file.existsSync() ? file.path : 'none, "dartpollo_mock init ${settings.schema.first}" writes a file'}''',
    );
    if (settings.stateFile case final path? when !settings.demo) {
      print('  Data file         $path');
    }
    if (settings.demo) {
      print('  Demo              visitors cannot change the settings');
    }
    if (!isLocal) {
      print('  Reachable from other computers on port ${server.port}');
    }
    _warnings(server.api);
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
