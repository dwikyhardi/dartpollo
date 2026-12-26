import 'package:dartpollo_generator/services/file_service.dart';
import 'package:test/test.dart';

void main() {
  group('FileService', () {
    group('extractBasename', () {
      test('should extract basename without extension from simple path', () {
        expect(FileService.extractBasename('file.dart'), equals('file'));
        expect(FileService.extractBasename('test.graphql'), equals('test'));
        expect(
          FileService.extractBasename('query.graphql.dart'),
          equals('query.graphql'),
        );
      });

      test('should extract basename from absolute path', () {
        expect(
          FileService.extractBasename('/path/to/file.dart'),
          equals('file'),
        );
        expect(
          FileService.extractBasename('/usr/local/bin/app.exe'),
          equals('app'),
        );
      });

      test('should handle files without extension', () {
        expect(FileService.extractBasename('README'), equals('README'));
        expect(
          FileService.extractBasename('/path/to/LICENSE'),
          equals('LICENSE'),
        );
      });

      test('should handle edge cases with dots', () {
        expect(FileService.extractBasename('.hidden'), equals('.hidden'));
        expect(FileService.extractBasename('.hidden.dart'), equals('.hidden'));
        expect(FileService.extractBasename('..'), equals('..'));
        expect(FileService.extractBasename('.'), equals('.'));
      });

      test('should throw ArgumentError for empty path', () {
        expect(
          () => FileService.extractBasename(''),
          throwsA(
            isA<ArgumentError>().having(
              (e) => e.message,
              'message',
              equals('Path cannot be empty'),
            ),
          ),
        );
      });
    });

    group('error cases and edge conditions', () {
      test('should handle paths with trailing separators', () {
        expect(FileService.extractBasename('path/to/file/'), equals('file'));
      });
    });
  });
}
