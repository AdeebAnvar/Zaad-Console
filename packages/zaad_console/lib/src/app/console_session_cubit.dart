import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/db/branch_identity.dart';
import '../core/db/folder_resolver.dart';
import '../core/db/pos_db.dart';
import '../core/db/sqlite_bootstrap.dart';

class ConsoleSessionState {
  const ConsoleSessionState({
    this.db,
    this.paths,
    this.identity,
    this.error,
    this.opening = false,
  });

  final PosDb? db;
  final ZaadFolderPaths? paths;
  final BranchIdentity? identity;
  final String? error;
  final bool opening;

  bool get hasDatabase => db != null;
}

/// Owns the primary database for one console instance.
class ConsoleSessionCubit extends Cubit<ConsoleSessionState> {
  ConsoleSessionCubit({
    String? logsDir,
    String? backupsDir,
    String? posInstallDir,
  })  : _logsDir = logsDir,
        _backupsDir = backupsDir,
        _posInstallDir = posInstallDir,
        super(const ConsoleSessionState());

  final String? _logsDir;
  final String? _backupsDir;
  String? _posInstallDir;
  String? _lastPath;

  Future<void> open(String path, {bool writable = false, String? posInstallDir}) async {
    await initializePlatformBindings();
    if (isClosed) return;

    if (posInstallDir != null) _posInstallDir = posInstallDir;
    _lastPath = path;

    state.db?.close();
    emit(const ConsoleSessionState(opening: true));

    final resolved = FolderResolver.resolve(
      path,
      logsDir: _logsDir,
      backupsDir: _backupsDir,
      posInstallDir: _posInstallDir,
    );
    if (resolved == null) {
      emit(ConsoleSessionState(
        error: 'Could not find pos.sqlite at:\n$path\n\n'
            'Pick a pos.sqlite file or a ZaadPOS folder containing local/pos.sqlite.',
      ));
      return;
    }

    final result = PosDb.open(
      dbPath: resolved.dbPath,
      zaadFolderPath: resolved.root,
      backupFolderPath: resolved.backupPath,
      readOnly: !writable,
    );
    if (!result.ok) {
      emit(ConsoleSessionState(error: result.error));
      return;
    }

    emit(ConsoleSessionState(
      db: result.db,
      paths: resolved,
      identity: BranchIdentity.load(result.db!),
    ));
  }

  Future<void> reopen({required bool writable}) async {
    final path = _lastPath ?? state.paths?.dbPath ?? state.db?.filePath;
    if (path == null) return;
    await open(path, writable: writable);
  }

  void closeDatabase() {
    state.db?.close();
    emit(const ConsoleSessionState());
  }

  @override
  Future<void> close() {
    state.db?.close();
    return super.close();
  }
}
