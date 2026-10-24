import 'dart:convert';
import 'dart:io';

import 'console_launch_request.dart';

/// Filesystem checks for a parsed [ConsoleLaunchRequest]. Everything is opened
/// with read access only.
abstract final class ConsoleLaunchValidator {
  static final _sqliteHeader = ascii.encode('SQLite format 3\u0000');

  /// Adds an error when the database is missing, unreadable or not SQLite.
  /// Unusable `--logs` / `--backups` folders are dropped with a warning, since
  /// the database can still be inspected without them.
  static Future<ConsoleLaunchRequest> validate(ConsoleLaunchRequest request) async {
    if (!request.canOpen) return request;

    final errors = <String>[];
    final warnings = <String>[];

    final dbError = await _checkDatabase(request.dbPath!);
    if (dbError != null) errors.add(dbError);

    final logsProblem = await _checkFolder(request.logsDir, '--logs');
    if (logsProblem != null) warnings.add(logsProblem);

    final backupsProblem = await _checkFolder(request.backupsDir, '--backups');
    if (backupsProblem != null) warnings.add(backupsProblem);

    return request.withProblems(
      errors: errors,
      warnings: warnings,
      dropLogsDir: logsProblem != null,
      dropBackupsDir: backupsProblem != null,
    );
  }

  static Future<String?> _checkDatabase(String path) async {
    final type = await FileSystemEntity.type(path);
    if (type == FileSystemEntityType.notFound) return 'Database not found: $path';
    if (type == FileSystemEntityType.directory) {
      return '--db must be a SQLite file, not a folder: $path';
    }

    RandomAccessFile? file;
    try {
      file = await File(path).open();
      final header = await file.read(_sqliteHeader.length);
      if (!_startsWith(header, _sqliteHeader)) {
        return 'Not a SQLite database: $path';
      }
      return null;
    } on FileSystemException catch (e) {
      return 'Database is not readable: $path\n${e.osError?.message ?? e.message}';
    } finally {
      await file?.close();
    }
  }

  static Future<String?> _checkFolder(String? path, String flag) async {
    if (path == null) return null;
    if (!await Directory(path).exists()) {
      return 'Ignored $flag: folder not found: $path';
    }
    try {
      await Directory(path).list().isEmpty;
      return null;
    } on FileSystemException catch (e) {
      return 'Ignored $flag: folder is not readable: $path\n${e.osError?.message ?? e.message}';
    }
  }

  static bool _startsWith(List<int> bytes, List<int> prefix) {
    if (bytes.length < prefix.length) return false;
    for (var i = 0; i < prefix.length; i++) {
      if (bytes[i] != prefix[i]) return false;
    }
    return true;
  }
}
