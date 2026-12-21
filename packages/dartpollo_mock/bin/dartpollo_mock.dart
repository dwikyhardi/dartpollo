import 'dart:io';

import 'package:dartpollo_mock/server.dart';

Future<void> main(List<String> arguments) async {
  exitCode = await runCommand(arguments);
  // A window opened with a double-click closes when the command ends, so
  // keep the message readable.
  if (exitCode != 0 && arguments.isEmpty && stdin.hasTerminal) {
    stdout.writeln('Press Enter to close this window.');
    stdin.readLineSync();
  }
  await stdout.flush();
  // A browser that is still opening must not keep the command running.
  exit(exitCode);
}
