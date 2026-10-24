import 'dart:io';

import 'package:path/path.dart' as p;

class DetectedPosDb {
  const DetectedPosDb({
    required this.dbPath,
    required this.source,
    required this.sizeBytes,
    required this.modified,
  });

  final String dbPath;

  /// Why this location was checked, e.g. "POS data folder pointer".
  final String source;
  final int sizeBytes;
  final DateTime modified;

  /// The `…/ZaadPOS` folder (parent of `local/`).
  String get zaadRoot => p.dirname(p.dirname(dbPath));
}

/// Finds ZaadPOS databases on this device using the same rules the POS uses to
/// place them (`AppDirectories` in the POS client): `<parent>/ZaadPOS/local/pos.sqlite`.
///
/// Read-only: only stats files and reads the POS's pointer file.
abstract final class PosDbLocator {
  static const appFolderName = 'ZaadPOS';
  static const localFolderName = 'local';
  static const dbFileName = 'pos.sqlite';

  /// Written by the POS on Windows: holds the parent folder it chose.
  static const windowsPointerFileName = 'data_parent_path.txt';

  /// Existing databases, best guess first: the POS's own pointer, then the
  /// largest file (the POS also prefers the largest existing database).
  static List<DetectedPosDb> findAll({
    Map<String, String>? environment,
    String? operatingSystem,
  }) {
    final env = environment ?? Platform.environment;
    final os = operatingSystem ?? Platform.operatingSystem;

    final candidates = <(String parent, String source)>[
      ...switch (os) {
        'windows' => _windowsParents(env),
        'android' => _androidParents(),
        'macos' => _macParents(env),
        'linux' => _linuxParents(env),
        _ => const <(String, String)>[],
      },
    ];

    final seen = <String>{};
    final pointed = <DetectedPosDb>[];
    final others = <DetectedPosDb>[];
    for (final (parent, source) in candidates) {
      final dbPath = p.normalize(
        p.join(parent, appFolderName, localFolderName, dbFileName),
      );
      if (!seen.add(dbPath.toLowerCase())) continue;
      final found = _stat(dbPath, source);
      if (found == null) continue;
      (source == _pointerSource ? pointed : others).add(found);
    }

    others.sort((a, b) => b.sizeBytes.compareTo(a.sizeBytes));
    return [...pointed, ...others];
  }

  static const _pointerSource = 'POS data folder pointer';

  static List<(String, String)> _windowsParents(Map<String, String> env) {
    final localAppData = env['LOCALAPPDATA'];
    final appData = env['APPDATA'];
    final profile = env['USERPROFILE'];
    final oneDrive = env['OneDrive'] ?? env['ONEDRIVE'];

    return [
      if (localAppData != null)
        ?_readPointer(
          p.join(localAppData, appFolderName, windowsPointerFileName),
        ),
      if (profile != null) (p.join(profile, 'Documents'), 'Documents'),
      if (localAppData != null) (localAppData, 'Local AppData'),
      // path_provider application support: %APPDATA%\<CompanyName>\<ProductName>.
      if (appData != null)
        (p.join(appData, 'Zaad', 'Zaad POS'), 'Roaming AppData'),
      if (oneDrive != null)
        (p.join(oneDrive, 'Documents'), 'OneDrive Documents'),
      if (profile != null)
        (p.join(profile, 'OneDrive', 'Documents'), 'OneDrive Documents'),
    ];
  }

  static List<(String, String)> _androidParents() => const [
    ('/storage/emulated/0/Documents', 'Shared Documents'),
    ('/sdcard/Documents', 'Shared Documents'),
  ];

  static List<(String, String)> _macParents(Map<String, String> env) {
    final home = env['HOME'];
    if (home == null) return const [];
    final parents = <(String, String)>[
      (p.join(home, 'Documents'), 'Documents'),
    ];
    // A sandboxed POS keeps Documents inside its container.
    final containers = Directory(p.join(home, 'Library', 'Containers'));
    try {
      for (final c in containers.listSync(followLinks: false)) {
        if (c is Directory) {
          parents.add((p.join(c.path, 'Data', 'Documents'), 'App container'));
        }
      }
    } on FileSystemException {
      // Not readable from a sandboxed console.
    }
    return parents;
  }

  static List<(String, String)> _linuxParents(Map<String, String> env) {
    final home = env['HOME'];
    if (home == null) return const [];
    return [(p.join(home, 'Documents'), 'Documents')];
  }

  static (String, String)? _readPointer(String pointerPath) {
    try {
      final file = File(pointerPath);
      if (!file.existsSync()) return null;
      final parent = file.readAsStringSync().trim();
      return parent.isEmpty ? null : (parent, _pointerSource);
    } on FileSystemException {
      return null;
    }
  }

  static DetectedPosDb? _stat(String dbPath, String source) {
    try {
      final stat = File(dbPath).statSync();
      if (stat.type != FileSystemEntityType.file || stat.size == 0) return null;
      return DetectedPosDb(
        dbPath: dbPath,
        source: source,
        sizeBytes: stat.size,
        modified: stat.modified,
      );
    } on FileSystemException {
      return null;
    }
  }
}
