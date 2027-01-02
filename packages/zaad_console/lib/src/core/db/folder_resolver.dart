import 'dart:io';

import 'package:path/path.dart' as p;

enum ZaadLogGroup {
  frontend('Frontend'),
  push('Push'),
  pull('Pull'),
  hub('Hub / MAIN'),
  other('Other logs');

  const ZaadLogGroup(this.label);
  final String label;
}

class ZaadLogFile {
  const ZaadLogFile({
    required this.path,
    required this.label,
    required this.definition,
    this.group = ZaadLogGroup.other,
  });

  final String path;
  final String label;
  final String definition;
  final ZaadLogGroup group;
}

class ZaadFolderPaths {
  const ZaadFolderPaths({
    required this.root,
    required this.dbPath,
    this.posInstallDir,
    this.backupPath,
    this.mediaPath,
    this.localPath,
    this.exportsPath,
    this.printsPath,
    this.logFiles = const [],
    this.backupFiles = const [],
    this.mediaFiles = const [],
  });

  final String root;
  final String dbPath;
  final String? posInstallDir;
  final String? backupPath;
  final String? mediaPath;
  final String? localPath;
  final String? exportsPath;
  final String? printsPath;
  final List<ZaadLogFile> logFiles;
  final List<String> backupFiles;
  final List<String> mediaFiles;
}

abstract final class FolderResolver {
  /// If [path] is a database file, use it directly (whether it is really
  /// SQLite is checked when it is opened).
  /// If [path] is a directory, look for `local/pos.sqlite` (ZaadPOS layout).
  /// [logsDir] is scanned for log files in addition to the ZaadPOS layout.
  /// [backupsDir] replaces the default `<root>/backup` folder.
  /// [posInstallDir] is the POS application folder (`C:\POS`), scanned for hub logs.
  static ZaadFolderPaths? resolve(
    String path, {
    String? logsDir,
    String? backupsDir,
    String? posInstallDir,
  }) {
    final normalized = p.normalize(path);
    final entity = FileSystemEntity.typeSync(normalized);

    ZaadFolderPaths layout(String root, String dbPath) {
      final backupPath = _existingDir(backupsDir ?? p.join(root, 'backup'));
      final mediaPath = _existingDir(p.join(root, 'media'));
      return ZaadFolderPaths(
        root: root,
        dbPath: dbPath,
        posInstallDir: posInstallDir != null && Directory(posInstallDir).existsSync()
            ? p.normalize(posInstallDir)
            : null,
        localPath: p.dirname(dbPath),
        backupPath: backupPath,
        mediaPath: mediaPath,
        exportsPath: _existingDir(p.join(root, 'exports')),
        printsPath: _existingDir(p.join(root, 'prints')),
        logFiles: _discoverLogFiles(
          root,
          logsDir: logsDir,
          posInstallDir: posInstallDir,
        ),
        backupFiles: backupPath == null ? const [] : _listFiles(backupPath),
        mediaFiles: mediaPath == null ? const [] : _listFiles(mediaPath, limit: 80),
      );
    }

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

  /// Scans well-known locations for ZaadPOS and POS-install log files.
  static List<ZaadLogFile> _discoverLogFiles(
    String root, {
    String? logsDir,
    String? posInstallDir,
  }) {
    final results = <ZaadLogFile>[];

    final candidates = <(String, String, ZaadLogGroup)>[
      (p.join(root, 'local', 'app.log'), 'Frontend app log', ZaadLogGroup.frontend),
      (p.join(root, 'local', 'flutter_app.log'), 'Flutter app log', ZaadLogGroup.frontend),
      (p.join(root, 'local', 'notifications_diag.log'), 'Notifications', ZaadLogGroup.frontend),
      (p.join(root, 'local', 'push_sync.log'), 'Cloud push', ZaadLogGroup.push),
      (p.join(root, 'local', 'push_sync.1.log'), 'Cloud push (previous)', ZaadLogGroup.push),
      (p.join(root, 'local', 'pull_sync.log'), 'Cloud pull', ZaadLogGroup.pull),
      (p.join(root, 'local', 'pull_sync.1.log'), 'Cloud pull (previous)', ZaadLogGroup.pull),
      (p.join(root, 'local', 'lan_sync_diag.log'), 'LAN pull / sync', ZaadLogGroup.pull),
      (p.join(root, 'local', 'day_closing_reconcile.log'), 'Day closing reconcile', ZaadLogGroup.other),
      (p.join(root, 'local', 'stock_save_timing.log'), 'Stock save timing', ZaadLogGroup.other),
      (p.join(root, 'app.log'), 'Frontend app log', ZaadLogGroup.frontend),
      (p.join(root, 'logs', 'hub-node.log'), 'Hub node', ZaadLogGroup.hub),
      (p.join(root, 'server', 'logs', 'hub-node.log'), 'Hub node (server)', ZaadLogGroup.hub),
      (p.join(root, 'server', 'data', 'hub-diag.log'), 'Hub diagnostics', ZaadLogGroup.hub),
    ];

    if (posInstallDir != null) {
      candidates.addAll([
        (p.join(posInstallDir, 'logs', 'hub-node.log'), 'Hub node (POS)', ZaadLogGroup.hub),
        (p.join(posInstallDir, 'server', 'data', 'hub-diag.log'), 'Hub diagnostics (POS)', ZaadLogGroup.hub),
        (p.join(posInstallDir, 'server', 'logs', 'hub-node.log'), 'Hub node (server)', ZaadLogGroup.hub),
      ]);
    }

    final seen = <String>{};
    for (final (filePath, label, group) in candidates) {
      _addLog(results, seen, filePath, label, group);
      _addRotated(results, seen, filePath, label, group);
    }

    for (final dir in [
      p.join(root, 'local'),
      p.join(root, 'server', 'logs'),
      p.join(root, 'server', 'data'),
      p.join(root, 'logs'),
      ?logsDir,
      if (posInstallDir != null) p.join(posInstallDir, 'logs'),
      if (posInstallDir != null) p.join(posInstallDir, 'server', 'data'),
      if (posInstallDir != null) p.join(posInstallDir, 'server', 'logs'),
    ]) {
      _scanDir(results, seen, dir);
    }

    results.sort((a, b) {
      final group = a.group.index.compareTo(b.group.index);
      if (group != 0) return group;
      return a.label.toLowerCase().compareTo(b.label.toLowerCase());
    });
    return results;
  }

  static void _scanDir(List<ZaadLogFile> results, Set<String> seen, String dir) {
    if (!Directory(dir).existsSync()) return;
    try {
      for (final f in Directory(dir).listSync()) {
        if (f is! File) continue;
        if (!_isLogFile(f.path)) continue;
        final normalized = p.normalize(f.path);
        if (seen.add(normalized)) {
          results.add(ZaadLogFile(
            path: normalized,
            label: _labelFor(normalized),
            definition: _definitionFor(normalized),
            group: _groupFor(normalized),
          ));
        }
      }
    } on FileSystemException {
      // Permission denied — skip.
    }
  }

  static void _addLog(
    List<ZaadLogFile> results,
    Set<String> seen,
    String filePath,
    String label,
    ZaadLogGroup group,
  ) {
    if (!File(filePath).existsSync()) return;
    final normalized = p.normalize(filePath);
    if (seen.add(normalized)) {
      results.add(ZaadLogFile(
        path: normalized,
        label: label,
        definition: _definitionFor(normalized),
        group: group,
      ));
    }
  }

  static void _addRotated(
    List<ZaadLogFile> results,
    Set<String> seen,
    String filePath,
    String label,
    ZaadLogGroup group,
  ) {
    for (var i = 1; i <= 5; i++) {
      _addLog(results, seen, '$filePath.$i', '$label.$i', group);
    }
    final dir = p.dirname(filePath);
    final base = p.basenameWithoutExtension(filePath);
    _addLog(results, seen, p.join(dir, '$base.1.log'), '$base.1.log', group);
  }

  static bool _isLogFile(String path) {
    final name = p.basename(path).toLowerCase();
    if (name.endsWith('.log')) return true;
    return RegExp(r'\.log\.\d+$').hasMatch(name);
  }

  /// Human-readable definition of a log file, shown in the Logs list.
  static String _definitionFor(String path) {
    final name = p.basename(path).toLowerCase();
    if (name.contains('app.log') || name.contains('flutter_app')) {
      return 'Frontend POS app events, startup, and runtime exceptions';
    }
    if (name.contains('notifications')) {
      return 'Notification channel, login, and websocket activity';
    }
    if (name.contains('push_sync')) {
      return 'Cloud push of local records to the tenant server';
    }
    if (name.contains('pull_sync')) {
      return 'Cloud pull of catalog and settings from the tenant server';
    }
    if (name.contains('lan_sync')) {
      return 'LAN pull and sync between MAIN and SUB devices';
    }
    if (name.contains('hub-node') || name.contains('hub_node')) {
      return 'MAIN hub Node process, HTTP, websocket, and crashes';
    }
    if (name.contains('hub-diag') || name.contains('hub_diag')) {
      return 'MAIN hub connection, identify, snapshot, and replay diagnostics';
    }
    if (name.contains('day_closing')) {
      return 'Day-closing reconciliation results';
    }
    if (name.contains('stock_save')) {
      return 'Stock save timing diagnostics';
    }
    if (name.contains('recovery')) {
      return 'Backup and recovery activity';
    }
    return 'Diagnostic log file';
  }

  static String _labelFor(String path) {
    final name = p.basename(path);
    final lower = name.toLowerCase();
    if (lower.startsWith('app.log')) return 'Frontend app log';
    if (lower.startsWith('flutter_app')) return 'Flutter app log';
    if (lower.startsWith('notifications')) return 'Notifications';
    if (lower.startsWith('push_sync')) return 'Cloud push';
    if (lower.startsWith('pull_sync')) return 'Cloud pull';
    if (lower.startsWith('lan_sync')) return 'LAN pull / sync';
    if (lower.startsWith('day_closing')) return 'Day closing reconcile';
    if (lower.startsWith('stock_save')) return 'Stock save timing';
    if (lower.contains('hub-node') || lower.contains('hub_node')) return 'Hub node';
    if (lower.contains('hub-diag') || lower.contains('hub_diag')) return 'Hub diagnostics';
    if (lower.contains('recovery')) return 'Backup recovery';
    return name;
  }

  static ZaadLogGroup _groupFor(String path) {
    final name = p.basename(path).toLowerCase();
    if (name.contains('hub-node') || name.contains('hub-diag') || name.contains('hub_')) {
      return ZaadLogGroup.hub;
    }
    if (name.contains('push_sync')) {
      return ZaadLogGroup.push;
    }
    if (name.contains('pull_sync') || name.contains('lan_sync') || name.contains('sync')) {
      return ZaadLogGroup.pull;
    }
    if (name.contains('app.log') ||
        name.contains('app.1.log') ||
        name.contains('flutter') ||
        name.contains('notification')) {
      return ZaadLogGroup.frontend;
    }
    return ZaadLogGroup.other;
  }

  static List<String> _listFiles(String dir, {int limit = 200}) {
    try {
      final files = Directory(dir)
          .listSync()
          .whereType<File>()
          .map((f) => f.path)
          .toList()
        ..sort();
      if (files.length <= limit) return files;
      return files.sublist(0, limit);
    } on FileSystemException {
      return const [];
    }
  }

  static String? _existingDir(String path) {
    final dir = Directory(path);
    return dir.existsSync() ? path : null;
  }
}
