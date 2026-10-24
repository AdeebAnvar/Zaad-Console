import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:path/path.dart' as p;

import '../../core/db/diagnostic_queries.dart';
import '../../core/db/folder_resolver.dart';
import '../../core/db/pos_db.dart';

class CompareState {
  const CompareState({
    this.dbA,
    this.dbB,
    this.aUsesPrimary = false,
    this.result,
    this.loading = false,
    this.error,
  });

  final PosDb? dbA;
  final PosDb? dbB;

  /// Side A is the console's primary database (not owned by this cubit).
  final bool aUsesPrimary;
  final CompareResult? result;
  final bool loading;
  final String? error;

  bool get canCompare => dbA != null && dbB != null;
}

/// Owns the extra databases opened for comparison. Side A defaults to the
/// primary database, which stays owned by the session.
class CompareCubit extends Cubit<CompareState> {
  CompareCubit({PosDb? primary})
      : _primary = primary,
        super(CompareState(dbA: primary, aUsesPrimary: primary != null));

  final PosDb? _primary;

  Future<void> openSideA(String path) => _openSide(isA: true, path: path);

  Future<void> openSideB(String path) => _openSide(isA: false, path: path);

  Future<void> _openSide({required bool isA, required String path}) async {
    final resolved = FolderResolver.resolve(path);
    if (resolved == null) {
      emit(_copy(error: 'Could not find pos.sqlite at:\n$path'));
      return;
    }

    final dbPath = p.normalize(resolved.dbPath);
    final other = isA ? state.dbB : state.dbA;
    if (other?.filePath == dbPath) {
      emit(_copy(error: 'Database A and B must be different files.'));
      return;
    }

    if (isA && _primary?.filePath == dbPath) {
      _closeOwnedA();
      emit(CompareState(dbA: _primary, dbB: state.dbB, aUsesPrimary: true));
    } else {
      final result = PosDb.open(
        dbPath: dbPath,
        zaadFolderPath: resolved.root,
        backupFolderPath: resolved.backupPath,
      );
      if (!result.ok) {
        emit(_copy(error: result.error));
        return;
      }
      if (isA) {
        _closeOwnedA();
        emit(CompareState(dbA: result.db, dbB: state.dbB));
      } else {
        state.dbB?.close();
        emit(CompareState(dbA: state.dbA, dbB: result.db, aUsesPrimary: state.aUsesPrimary));
      }
    }

    if (state.canCompare) await run();
  }

  void clearSideA() {
    _closeOwnedA();
    emit(CompareState(dbB: state.dbB));
  }

  void clearSideB() {
    state.dbB?.close();
    emit(CompareState(dbA: state.dbA, aUsesPrimary: state.aUsesPrimary));
  }

  Future<void> swapSides() async {
    final a = state.dbA;
    final b = state.dbB;
    if (a == null || b == null || state.aUsesPrimary) return;
    emit(CompareState(dbA: b, dbB: a));
    await run();
  }

  Future<void> run() async {
    final a = state.dbA;
    final b = state.dbB;
    if (a == null || b == null) return;
    if (a.filePath == b.filePath) {
      emit(_copy(error: 'Select two different database files.'));
      return;
    }

    emit(CompareState(dbA: a, dbB: b, aUsesPrimary: state.aUsesPrimary, result: state.result, loading: true));
    try {
      final result = await a.compareWith(b);
      if (!isClosed) emit(CompareState(dbA: a, dbB: b, aUsesPrimary: state.aUsesPrimary, result: result));
    } catch (e) {
      if (!isClosed) {
        emit(CompareState(dbA: a, dbB: b, aUsesPrimary: state.aUsesPrimary, error: e.toString()));
      }
    }
  }

  CompareState _copy({String? error}) => CompareState(
        dbA: state.dbA,
        dbB: state.dbB,
        aUsesPrimary: state.aUsesPrimary,
        result: state.result,
        error: error,
      );

  void _closeOwnedA() {
    if (!state.aUsesPrimary) state.dbA?.close();
  }

  @override
  Future<void> close() {
    _closeOwnedA();
    state.dbB?.close();
    return super.close();
  }
}
