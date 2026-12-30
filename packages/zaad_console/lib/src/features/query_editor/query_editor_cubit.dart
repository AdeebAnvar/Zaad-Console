import 'package:flutter_bloc/flutter_bloc.dart';

import '../../app/console_edit_cubit.dart';
import '../../core/db/pos_db.dart';
import '../../core/sql/sql_runner.dart';

class QueryEditorState {
  const QueryEditorState({
    this.draft = '',
    this.lastSql,
    this.result,
    this.running = false,
  });

  final String draft;
  final String? lastSql;
  final SqlRunResult? result;
  final bool running;

  QueryEditorState copyWith({
    String? draft,
    String? lastSql,
    SqlRunResult? result,
    bool? running,
    bool clearResult = false,
  }) {
    return QueryEditorState(
      draft: draft ?? this.draft,
      lastSql: lastSql ?? this.lastSql,
      result: clearResult ? null : (result ?? this.result),
      running: running ?? this.running,
    );
  }
}

class QueryEditorCubit extends Cubit<QueryEditorState> {
  QueryEditorCubit(this._db, {this.edit}) : super(const QueryEditorState());

  final PosDb _db;
  final ConsoleEditCubit? edit;

  void setDraft(String sql) => emit(state.copyWith(draft: sql));

  void run(String sql) {
    if (state.running || sql.trim().isEmpty) return;
    emit(state.copyWith(running: true, draft: sql));
    final allowWrite = edit?.state.unlocked == true && !_db.readOnly;
    final result = SqlRunner.run(_db, sql, allowWrite: allowWrite);
    if (allowWrite && result.ok && _looksLikeWrite(sql)) {
      edit?.recordChange(action: 'sql', table: '', sql: sql);
    }
    emit(state.copyWith(
      running: false,
      lastSql: sql,
      result: result,
    ));
  }

  void clearResult() => emit(state.copyWith(clearResult: true, lastSql: null));

  static bool _looksLikeWrite(String sql) {
    final trimmed = sql.trimLeft().toUpperCase();
    return trimmed.startsWith('INSERT') ||
        trimmed.startsWith('UPDATE') ||
        trimmed.startsWith('DELETE') ||
        trimmed.startsWith('REPLACE');
  }
}
