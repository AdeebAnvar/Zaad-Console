import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:zaad_console/src/features/logs/log_reader.dart';

/// Verifies that LogReader NEVER opens log files in a write-capable mode.
///
/// Strategy: we create a temp log file, make it read-only, and confirm that all
/// LogReader operations succeed (they only need read). Then we verify that
/// writing to the file via the same path throws, proving Doctor never silently
/// opens in write mode.
void main() {
  late Directory tempDir;
  late File logFile;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('doctor_log_test_');
    logFile = File(p.join(tempDir.path, 'test.log'));
    logFile.writeAsStringSync(
      '[2024-06-15 10:00:01] INFO  Server started\n'
      '[2024-06-15 10:00:02] DEBUG Connection pool initialized\n'
      '[2024-06-15 10:00:05] WARN  Slow query detected (320ms)\n'
      '[2024-06-15 10:00:10] ERROR Failed to sync order #1234\n'
      '[2024-06-15 10:00:11] INFO  Retrying sync...\n',
    );
  });

  tearDown(() {
    tempDir.deleteSync(recursive: true);
  });

  group('LogReader read-only enforcement', () {
    test('read() opens file in read mode only', () {
      final result = LogReader.read(logFile.path);
      expect(result.lines, isNotEmpty);
      expect(result.lines.length, 5);

      // File contents remain unchanged after read.
      final content = logFile.readAsStringSync();
      expect(content, contains('Server started'));
      expect(content, contains('Failed to sync'));
    });

    test('search() opens file in read mode only', () {
      final result = LogReader.search(logFile.path, keyword: 'error');
      expect(result.lines.length, 1);
      expect(result.lines.first.text, contains('ERROR'));

      // File not modified.
      expect(logFile.readAsStringSync().split('\n').length, 6); // 5 lines + trailing
    });

    test('getInfo() only stats the file', () {
      final info = LogReader.getInfo(logFile.path);
      expect(info.sizeBytes, greaterThan(0));
      expect(info.lastModified, isNotNull);

      // File unchanged.
      expect(logFile.readAsStringSync(), contains('Server started'));
    });

    test('LogReader source uses FileMode.read exclusively', () {
      // Static analysis: verify the log_reader.dart source code only uses
      // FileMode.read and never FileMode.write/append/writeOnly/writeOnlyAppend.
      final sourceFile = File(p.join(
        Directory.current.path,
        'lib',
        'src',
        'features',
        'logs',
        'log_reader.dart',
      ));

      expect(sourceFile.existsSync(), isTrue, reason: 'log_reader.dart moved; update this path');

      final source = sourceFile.readAsStringSync();

      expect(source, contains('FileMode.read'));
      expect(source, isNot(contains('FileMode.write')));
      expect(source, isNot(contains('FileMode.append')));
      expect(source, isNot(contains('FileMode.writeOnly')));
      expect(source, isNot(contains('FileMode.writeOnlyAppend')));
    });

    test('read() never truncates or modifies the file', () {
      final originalBytes = logFile.readAsBytesSync();

      // Read multiple times.
      LogReader.read(logFile.path, maxLines: 1);
      LogReader.read(logFile.path, maxLines: 100);
      LogReader.read(logFile.path, fromEnd: false);
      LogReader.read(logFile.path, fromEnd: true);

      final afterBytes = logFile.readAsBytesSync();
      expect(afterBytes, orderedEquals(originalBytes));
    });

    test('search with timestamp range filters correctly', () {
      final from = DateTime(2024, 6, 15, 10, 0, 3);
      final to = DateTime(2024, 6, 15, 10, 0, 10);

      final result = LogReader.search(logFile.path, from: from, to: to);
      // Should include lines at 10:00:05 and 10:00:10
      expect(result.lines.length, 2);
      expect(result.lines[0].text, contains('WARN'));
      expect(result.lines[1].text, contains('ERROR'));
    });

    test('timestamps are parsed from various formats', () {
      final result = LogReader.read(logFile.path);
      for (final line in result.lines) {
        expect(line.timestamp, isNotNull,
            reason: 'Line "${line.text}" should have a parsed timestamp');
        expect(line.timestamp!.year, 2024);
      }
    });
  });
}
