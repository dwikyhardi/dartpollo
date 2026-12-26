import 'package:path/path.dart' as p;

/// Service responsible for file operations including path manipulation,
/// validation, and file system abstractions.
class FileService {
  /// Private constructor to prevent instantiation.
  const FileService._();

  /// Extracts the basename without extension from a file path
  ///
  /// Example:
  /// - extractBasename('/path/to/file.dart') returns 'file'
  /// - extractBasename('file.graphql.dart') returns 'file'
  static String extractBasename(String path) {
    if (path.isEmpty) {
      throw ArgumentError('Path cannot be empty');
    }

    return p.basenameWithoutExtension(path);
  }
}
