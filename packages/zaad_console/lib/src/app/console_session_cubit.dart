import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/db/folder_resolver.dart';
import '../core/db/pos_db.dart';
import '../core/db/sqlite_bootstrap.dart';

class ConsoleSessionState {
  const ConsoleSessionState({this.db, this.paths, this.error, this.opening = false});

  final PosDb? db;
  final ZaadFolderPaths? paths;
  final String? error;
  final bool opening;

  bool get hasDatabase => db != null;
}

/// Owns the primary read-only database for one console instance.
class ConsoleSessionCubit extends Cubit<ConsoleSessionState> {
  ConsoleSessionCubit({String? logsDir, String? backupsDir})
      : _logsDir = logsDir,
        _backupsDir = backupsDir,
        super(const ConsoleSessionState());

  final String? _logsDir;
  final String? _backupsDir;

  Future<void> open(String path) async {
    await initializePlatformBindings();
    if (isClosed) return;

    state.db?.close();
    emit(const ConsoleSessionState(opening: true));

    final resolved = FolderResolver.resolve(path, logsDir: _logsDir, backupsDir: _backupsDir);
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
    );
    if (!result.ok) {
      emit(ConsoleSessionState(error: result.error));
      return;
    }

    emit(ConsoleSessionState(db: result.db, paths: resolved));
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
