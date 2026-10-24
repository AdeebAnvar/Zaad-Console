import 'dart:io';

import 'package:path/path.dart' as p;

class ZaadLogFile {
  const ZaadLogFile({required this.path, required this.label});

  final String path;
  final String label;
}

class ZaadFolderPaths {
  const ZaadFolderPaths({
    required this.root,
    required this.dbPath,
    this.backupPath,
    this.mediaPath,
    this.localPath,
    this.logFiles = const [],
  });

  final String root;
  final String dbPath;
  final String? backupPath;
  final String? mediaPath;
  final String? localPath;
  final List<ZaadLogFile> logFiles;
}

abstract final class FolderResolver {
  /// If [path] is a database file, use it directly (whether it is really
  /// SQLite is checked when it is opened).
  /// If [path] is a directory, look for `local/pos.sqlite` (ZaadPOS layout).
  /// [logsDir] is scanned for `*.log` files in addition to the ZaadPOS layout.
  /// [backupsDir] replaces the default `<root>/backup` folder.
  static ZaadFolderPaths? resolve(String path, {String? logsDir, String? backupsDir}) {
    final normalized = p.normalize(path);
    final entity = FileSystemEntity.typeSync(normalized);

    ZaadFolderPaths layout(String root, String dbPath) => ZaadFolderPaths(
          root: root,
          dbPath: dbPath,
          localPath: p.dirname(dbPath),
          backupPath: _existingDir(backupsDir ?? p.join(root, 'backup')),
          mediaPath: _existingDir(p.join(root, 'media')),
          logFiles: _discoverLogFiles(root, logsDir: logsDir),
        );

    if (entity == FileSystemEntityType.file) {
      return layout(p.dirname(p.dirname(normalized)), normalized);
    }

    if (entity == FileSystemEntityType.directory) {
      final localDb = p.join(normalized, 'local', 'pos.sqlite');
      if (File(localDb).existsSync()) return layout(normalized, localDb);

      final directDb = p.join(normalized, 'pos.sqlite');
      if (File(directDb).existsSync()) return layout(normalized, directDb);
    }

    return null;
  }

  /// Scans well-known locations for ZaadPOS log files.
  static List<ZaadLogFile> _discoverLogFiles(String root, {String? logsDir}) {
    final results = <ZaadLogFile>[];

    final candidates = <(String, String)>[
      (p.join(root, 'server', 'logs', 'hub-node.log'), 'hub-node.log (server)'),
      (p.join(root, 'server', 'hub-node.log'), 'hub-node.log (server)'),
      (p.join(root, 'logs', 'hub-node.log'), 'hub-node.log'),
      (p.join(root, 'hub-node.log'), 'hub-node.log'),
      (p.join(root, 'local', 'day_closing_reconcile.log'), 'day_closing_reconcile.log'),
      (p.join(root, 'day_closing_reconcile.log'), 'day_closing_reconcile.log'),
      (p.join(root, 'local', 'app.log'), 'app.log (Flutter)'),
      (p.join(root, 'app.log'), 'app.log (Flutter)'),
      (p.join(root, 'local', 'flutter_app.log'), 'flutter_app.log'),
      (p.join(root, 'logs', 'app.log'), 'app.log'),
    ];

    final seen = <String>{};
    for (final (filePath, label) in candidates) {
      if (File(filePath).existsSync() && seen.add(p.normalize(filePath))) {
        results.add(ZaadLogFile(path: filePath, label: label));
      }
    }

    // Also pick up any .log files in local/ or server/logs/ not yet matched.
    for (final dir in [
      p.join(root, 'local'),
      p.join(root, 'server', 'logs'),
      p.join(root, 'logs'),
      ?logsDir,
    ]) {
      if (!Directory(dir).existsSync()) continue;
      try {
        for (final f in Directory(dir).listSync()) {
          if (f is! File) continue;
          if (!f.path.toLowerCase().endsWith('.log')) continue;
          final normalized = p.normalize(f.path);
          if (seen.add(normalized)) {
            results.add(ZaadLogFile(path: normalized, label: p.basename(normalized)));
          }
        }
      } on FileSystemException {
        // Permission denied — skip.
      }
    }

    return results;
  }

  static String? _existingDir(String path) {
    final dir = Directory(path);
    return dir.existsSync() ? path : null;
  }
}
