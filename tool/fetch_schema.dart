import 'dart:async';
import 'dart:developer' as $dev;
import 'dart:io';

import 'package:args/args.dart';
import 'package:http/http.dart' as http;

import 'introspection.dart';

Future<String> fetchGraphQLSchemaStringFromURL(
  String graphqlEndpoint, {
  http.Client? client,
  Map<String, String>? headers,
}) async {
  final httpClient = client ?? http.Client();

  final requestHeaders = <String, String>{
    'Content-Type': 'application/json',
    if (headers != null) ...headers,
  };

  final response = await httpClient.post(
    Uri.parse(graphqlEndpoint),
    headers: requestHeaders,
    body:
        '{"operationName":"IntrospectionQuery","query":${_jsonEncode(introspectionQuery)}}',
  );

  return response.body;
}

String _jsonEncode(String value) {
  return '"${value.replaceAll('\\', '\\\\').replaceAll('"', '\\"').replaceAll('\n', '\\n')}"';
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
  final results = parser.parse(args);

  if (results['help'] as bool || args.isEmpty) {
    return $dev.log(parser.usage);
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

  final jsonResponse = await fetchGraphQLSchemaStringFromURL(
    results['endpoint'] as String,
    headers: headers.isNotEmpty ? headers : null,
  );

  final outputJson = results['json'] as bool;
  final output = outputJson
      ? jsonResponse
      : introspectionJsonToSdl(jsonResponse);

  File(results['output'] as String).writeAsStringSync(output, flush: true);
}
