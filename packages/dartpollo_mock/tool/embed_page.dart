import 'dart:io';

/// Puts the files of `control/` into a Dart file, because a compiled command
/// cannot read the files of its package.
///
/// Run `dart tool/embed_page.dart` after changing them. A test fails if you
/// forget.
void main() => File('lib/src/server/page.g.dart').writeAsStringSync(embed());

String embed() {
  const files = {
    '': ('index.html', 'text/html; charset=utf-8'),
    'page.css': ('page.css', 'text/css; charset=utf-8'),
    // Git ignores .js files in this repository.
    'page.js': ('page.mjs', 'text/javascript; charset=utf-8'),
  };
  final out = StringBuffer('''
// Made by tool/embed_page.dart from the files in control/. Do not edit.

/// The files of the control page: their type and text by name.
const controlPage = <String, (String, String)>{
''');
  for (final MapEntry(key: name, value: (file, type)) in files.entries) {
    final text = File('control/$file').readAsStringSync();
    if (text.contains("'''")) throw StateError("$file must not contain '''.");
    out.write("  '$name': (\n    '$type',\n    r'''\n$text''',\n  ),\n");
  }
  out.write('};\n');
  return '$out';
}
