import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/db/diagnostic_queries.dart';
import '../../core/db/pos_db.dart';

class DiagnosticsState {
  const DiagnosticsState({this.checks = const [], this.loading = false, this.error});

  final List<DiagnosticCheck> checks;
  final bool loading;
  final String? error;
}

class DiagnosticsCubit extends Cubit<DiagnosticsState> {
  DiagnosticsCubit(this._db) : super(const DiagnosticsState()) {
    refresh();
  }

  final PosDb _db;

  Future<void> refresh() async {
    emit(DiagnosticsState(checks: state.checks, loading: true));
    try {
      final checks = await _db.loadDiagnosticChecks();
      if (!isClosed) emit(DiagnosticsState(checks: checks));
    } catch (e) {
      if (!isClosed) emit(DiagnosticsState(checks: state.checks, error: e.toString()));
    }
  }
}
