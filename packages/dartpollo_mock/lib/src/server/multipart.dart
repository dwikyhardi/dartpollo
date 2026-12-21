import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

/// Reads the parts of a `multipart/form-data` body one after the other.
///
/// It never holds more than one chunk of a part, so large files need little
/// memory. Throws a [FormatException] when the body is broken.
///
/// `package:mime` is not used here: a broken body makes it throw outside of its
/// stream, which nobody can catch and which leaves the request open.
class MultipartReader {
  MultipartReader(Stream<List<int>> body, String boundary)
    : _chunks = StreamIterator(body),
      _delimiter = latin1.encode('\r\n--$boundary');

  static const _maxHeaderBytes = 8192;
  static final Uint8List _headerEnd = ascii.encode('\r\n\r\n');

  final StreamIterator<List<int>> _chunks;
  final Uint8List _delimiter;

  // The first boundary has no line break before it.
  Uint8List _buffer = ascii.encode('\r\n');
  bool _isInPart = true;

  /// The headers of the next part, or null after the last one. Skips what was
  /// not read of the part before.
  Future<Map<String, String>?> next() async {
    if (_isInPart) await read((_) {});
    while (_buffer.length < 2) {
      await _more();
    }
    if (_buffer[0] == 0x2d && _buffer[1] == 0x2d) return null;
    int end;
    while ((end = _find(_headerEnd)) < 0) {
      if (_buffer.length > _maxHeaderBytes) {
        throw const FormatException('The headers of a part are too long.');
      }
      await _more();
    }
    final lines = utf8.decode(
      Uint8List.sublistView(_buffer, 0, end),
      allowMalformed: true,
    );
    _drop(end + _headerEnd.length);
    _isInPart = true;
    return {
      for (final line in lines.split('\r\n'))
        if (line.indexOf(':') case final colon when colon > 0)
          line.substring(0, colon).toLowerCase(): line
              .substring(colon + 1)
              .trim(),
    };
  }

  /// Gives the content of the part to [use], piece by piece.
  Future<void> read(void Function(Uint8List piece) use) async {
    int end;
    while ((end = _find(_delimiter)) < 0) {
      // The end of the buffer can be the start of the delimiter.
      final safe = _buffer.length - _delimiter.length + 1;
      if (safe > 0) {
        use(Uint8List.sublistView(_buffer, 0, safe));
        _drop(safe);
      }
      await _more();
    }
    use(Uint8List.sublistView(_buffer, 0, end));
    _drop(end + _delimiter.length);
    _isInPart = false;
  }

  /// Drops the rest of the body. A client that is still sending does not see
  /// the answer.
  Future<void> finish() async {
    try {
      while (await _chunks.moveNext()) {}
    } on Object {
      // The answer does not depend on the rest.
    }
  }

  Future<void> _more() async {
    if (!await _chunks.moveNext()) {
      throw const FormatException('The body ends too early.');
    }
    final chunk = _chunks.current;
    _buffer = Uint8List(_buffer.length + chunk.length)
      ..setAll(0, _buffer)
      ..setAll(_buffer.length, chunk);
  }

  void _drop(int count) => _buffer = Uint8List.sublistView(_buffer, count);

  int _find(Uint8List pattern) {
    final last = _buffer.length - pattern.length;
    for (var i = 0; i <= last; i++) {
      var j = 0;
      while (j < pattern.length && _buffer[i + j] == pattern[j]) {
        j++;
      }
      if (j == pattern.length) return i;
    }
    return -1;
  }
}
