// MockFile.of reads classes that this package does not know.
// ignore_for_file: avoid_dynamic_calls

/// A file that was sent with an operation. Its content is not kept.
class MockFile {
  const MockFile({this.name, this.type = defaultType, this.size = 0});

  static const defaultType = 'application/octet-stream';

  /// Reads a `MultipartFile` of `package:dio` or `package:http`, which are the
  /// files that the links of these packages send. Returns null for all else.
  ///
  /// Both have the same members, so this package needs neither of them.
  static MockFile? of(dynamic object) {
    try {
      final (name, type, size) = (
        object.filename,
        object.contentType?.mimeType,
        object.length,
      );
      return name is String? && type is String? && size is int
          ? MockFile(name: name, type: type ?? defaultType, size: size)
          : null;
      // ignore: avoid_catching_errors, the only way to ask for a member
    } on NoSuchMethodError {
      return null;
    }
  }

  final String? name;

  /// The media type, such as `image/png`.
  final String type;

  /// The size in bytes.
  final int size;

  Map<String, Object?> toJson() => {'name': name, 'type': type, 'size': size};

  @override
  String toString() => 'file ${name ?? 'without a name'}';
}
