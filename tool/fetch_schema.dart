import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:http/http.dart' as http;

import 'introspection.dart';

Future<http.Response> fetchGraphQLSchemaFromURL(
  String graphqlEndpoint, {
  Map<String, String>? headers,
}) async {
  final httpClient = http.Client();

  final requestHeaders = <String, String>{
    'Content-Type': 'application/json',
    if (headers != null) ...headers,
  };

  Future<http.Response> ask(String query) => httpClient.post(
    Uri.parse(graphqlEndpoint),
    headers: requestHeaders,
    body: jsonEncode({'operationName': 'IntrospectionQuery', 'query': query}),
  );

  try {
    final response = await ask(introspectionQuery);
    if (_toSdl(response.body) != null || !_hasErrors(response.body)) {
      return response;
    }
    return await ask(olderIntrospectionQuery);
  } finally {
    // An open connection keeps the program running for 15 seconds.
    httpClient.close();
  }
}

void main(List<String> args) async {
  final parser = ArgParser()
    ..addFlag('help', abbr: 'h', help: 'Show this help', negatable: false)
    ..addOption(
      'endpoint',
      abbr: 'e',
      help: 'Endpoint to hit to get the schema',
    )
    ..addOption('output', abbr: 'o', help: 'File to output the schema to')
    ..addOption(
      'authorization',
      abbr: 'a',
      help: 'Authorization header value (e.g., "Bearer <token>")',
    )
    ..addMultiOption(
      'header',
      abbr: 'H',
      help: 'Additional headers in "Key: Value" format (can be repeated)',
    )
    ..addFlag(
      'json',
      help: 'Output raw JSON introspection result instead of SDL',
      negatable: false,
    );

  Never wrongUsage(String message) {
    stderr.writeln('$message\n\n${parser.usage}');
    exit(64);
  }

  final ArgResults results;
  try {
    results = parser.parse(args);
  } on FormatException catch (e) {
    wrongUsage(e.message);
  }

  if (results['help'] as bool || args.isEmpty) {
    return stdout.writeln(parser.usage);
  }

  final endpoint = results['endpoint'] as String?;
  final outputPath = results['output'] as String?;
  if (endpoint == null) wrongUsage('The option --endpoint is missing.');
  if (outputPath == null) wrongUsage('The option --output is missing.');
  if (!RegExp('^https?://[^/]', caseSensitive: false).hasMatch(endpoint) ||
      Uri.tryParse(endpoint) == null) {
    wrongUsage(
      'The endpoint is not a web address such as https://example.com/graphql.',
    );
  }

  final headers = <String, String>{};

  final authorization = results['authorization'] as String?;
  if (authorization != null) {
    headers['Authorization'] = authorization;
  }

  final rawHeaders = results['header'] as List<String>;
  for (final h in rawHeaders) {
    final index = h.indexOf(':');
    if (index > 0) {
      headers[h.substring(0, index).trim()] = h.substring(index + 1).trim();
    }
  }

  Never fail(String message) {
    stderr.writeln(message);
    exit(1);
  }

  final http.Response response;
  try {
    response = await fetchGraphQLSchemaFromURL(endpoint, headers: headers);
  } on http.ClientException catch (e) {
    fail('The request failed: ${e.message}');
  } on IOException catch (e) {
    fail('The request failed: $e');
  } on FormatException {
    // Its message holds the value, which can be a key.
    fail('A header has a name or a value that cannot be sent.');
  }

  final sdl = _toSdl(response.body);
  if (sdl == null) {
    fail(
      'The server answered with status ${response.statusCode} and no schema, '
      'so nothing was written:\n${_excerpt(response.body, headers.values)}',
    );
  }

  File(outputPath).writeAsStringSync(
    results['json'] as bool ? response.body : sdl,
    flush: true,
  );
}

/// The schema in [answer], or null when there is none.
String? _toSdl(String answer) {
  try {
    final sdl = introspectionJsonToSdl(answer);
    return sdl.trim().isEmpty ? null : sdl;
  } on Object {
    return null;
  }
}

bool _hasErrors(String answer) {
  try {
    return (jsonDecode(answer) as Map)['errors'] != null;
  } on Object {
    return false;
  }
}

/// The start of [answer], without the [secrets] that a server may repeat.
String _excerpt(String answer, Iterable<String> secrets) {
  var text = answer;
  // A server may repeat only a part, such as the token of "Bearer <token>".
  // The longest first: a short part can be inside a longer one.
  final parts = [
    for (final secret in secrets) ...secret.split(RegExp(r'[\s,;="\\]+')),
  ]..sort((a, b) => b.length - a.length);
  for (final part in parts) {
    if (part.isNotEmpty) text = text.replaceAll(_anySpelling(part), '***');
  }
  return text.length > 500 ? '${text.substring(0, 500)}…' : text;
}

/// Finds [text], also when JSON has a slash as `\/` or a character as `\u002B`.
RegExp _anySpelling(String text) => RegExp(
  text.codeUnits.map((unit) {
    final hex = unit.toRadixString(16).padLeft(4, '0');
    final slash = unit == 0x2F ? r'|\\/' : '';
    return '(?:${RegExp.escape(String.fromCharCode(unit))}'
        '|\\\\u(?:$hex|${hex.toUpperCase()})$slash)';
  }).join(),
);
