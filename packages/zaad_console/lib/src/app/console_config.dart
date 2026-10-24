import 'dart:typed_data';

import '../core/security/console_unlock_verifier.dart';

/// File dialogs, supplied only by builds that are allowed to browse the disk
/// (the standalone runner). Embedded hosts leave it null, which hides every
/// pick/save action in the console.
abstract interface class ConsoleFilePicker {
  /// Returns a readable path to a `.sqlite` / `.db` file, or null if cancelled.
  Future<String?> pickDatabase({String? dialogTitle});

  /// Returns a folder path (e.g. a ZaadPOS root), or null if cancelled.
  Future<String?> pickFolder({String? dialogTitle});

  /// Asks for a destination and writes [bytes] there. Returns the saved path.
  Future<String?> saveFile({
    required String fileName,
    required Uint8List bytes,
    String? dialogTitle,
    List<String>? allowedExtensions,
  });
}

class ConsoleConfig {
  const ConsoleConfig({
    required this.dbPath,
    required this.deviceId,
    this.logsDir,
    this.backupsDir,
    this.tenantId,
    this.allowEditMode = false,
    this.protectedTables = const {},
    this.unlockVerifier,
    this.filePicker,
  });

  /// `pos.sqlite` file, or a ZaadPOS folder containing `local/pos.sqlite`.
  final String dbPath;

  /// Extra folder scanned for `*.log` files, in addition to the ZaadPOS layout.
  final String? logsDir;

  /// The POS's own backup folder. Read only: the console never writes,
  /// rotates or deletes POS backups. Defaults to `<ZaadPOS root>/backup`.
  final String? backupsDir;

  final String deviceId;

  final String? tenantId;

  /// When false, edit-mode unlock UI is not shown at all.
  final bool allowEditMode;

  /// Tables that need a second typed confirmation before any write.
  final Set<String> protectedTables;

  final ConsoleUnlockVerifier? unlockVerifier;

  /// Null in embedded mode: no file browsing, only [dbPath] is opened.
  final ConsoleFilePicker? filePicker;

  bool get canPickFiles => filePicker != null;
}
