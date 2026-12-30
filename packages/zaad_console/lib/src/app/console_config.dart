import 'dart:typed_data';

import '../core/security/console_unlock_verifier.dart';

/// File dialogs, supplied only by builds that are allowed to browse the disk
/// (the standalone runner, or POS when a path needs correcting).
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
    this.zaadPosDir,
    this.posInstallDir,
    this.apiBaseUrl,
    this.allowEditMode = false,
    this.allowPathEdit = false,
    this.protectedTables = const {
      'sync_inbox',
      'sync_outbox',
      'sessions',
      'sqlite_sequence',
    },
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

  /// Shop data folder (`Documents/ZaadPOS`): DB, media, logs, backups.
  final String? zaadPosDir;

  /// POS application folder (`C:\POS` in production): exe, hub, hub logs.
  final String? posInstallDir;

  /// Tenant REST root used for support unlock and edit audit.
  final String? apiBaseUrl;

  /// When false, edit-mode unlock UI is not shown at all.
  final bool allowEditMode;

  /// When true, Open can correct the auto-filled folders with one click.
  final bool allowPathEdit;

  /// Tables that need a second typed confirmation before any write.
  final Set<String> protectedTables;

  final ConsoleUnlockVerifier? unlockVerifier;

  /// Null when the host does not allow browsing. Embedded POS still passes a
  /// picker when [allowPathEdit] is true.
  final ConsoleFilePicker? filePicker;

  bool get canPickFiles => filePicker != null;

  ConsoleConfig copyWith({
    String? dbPath,
    String? deviceId,
    String? logsDir,
    String? backupsDir,
    String? tenantId,
    String? zaadPosDir,
    String? posInstallDir,
    String? apiBaseUrl,
    bool? allowEditMode,
    bool? allowPathEdit,
    Set<String>? protectedTables,
    ConsoleUnlockVerifier? unlockVerifier,
    ConsoleFilePicker? filePicker,
  }) {
    return ConsoleConfig(
      dbPath: dbPath ?? this.dbPath,
      deviceId: deviceId ?? this.deviceId,
      logsDir: logsDir ?? this.logsDir,
      backupsDir: backupsDir ?? this.backupsDir,
      tenantId: tenantId ?? this.tenantId,
      zaadPosDir: zaadPosDir ?? this.zaadPosDir,
      posInstallDir: posInstallDir ?? this.posInstallDir,
      apiBaseUrl: apiBaseUrl ?? this.apiBaseUrl,
      allowEditMode: allowEditMode ?? this.allowEditMode,
      allowPathEdit: allowPathEdit ?? this.allowPathEdit,
      protectedTables: protectedTables ?? this.protectedTables,
      unlockVerifier: unlockVerifier ?? this.unlockVerifier,
      filePicker: filePicker ?? this.filePicker,
    );
  }
}
