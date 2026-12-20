import 'dart:io';

import 'package:dartpollo_mock/server.dart';

Future<void> main(List<String> arguments) async {
  exitCode = await runCommand(arguments);
  await stdout.flush();
}
