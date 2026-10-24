import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/db/pos_db.dart';
import '../../core/sql/sql_runner.dart';

class SqlHistoryEntry {
  const SqlHistoryEntry({required this.sql, required this.result});

  final String sql;
  final SqlRunResult result;
}

class QueryEditorState {
  const QueryEditorState({this.draft = '', this.history = const [], this.running = false});

  final String draft;
  final List<SqlHistoryEntry> history;
  final bool running;

  QueryEditorState copyWith({String? draft, List<SqlHistoryEntry>? history, bool? running}) {
    return QueryEditorState(
      draft: draft ?? this.draft,
      history: history ?? this.history,
      running: running ?? this.running,
    );
  }
}

class QueryEditorCubit extends Cubit<QueryEditorState> {
  QueryEditorCubit(this._db) : super(const QueryEditorState());

  final PosDb _db;

  void setDraft(String sql) => emit(state.copyWith(draft: sql));

  void run(String sql) {
    if (state.running || sql.trim().isEmpty) return;
    emit(state.copyWith(running: true, draft: sql));
    final result = SqlRunner.run(_db, sql);
    emit(state.copyWith(
      running: false,
      history: [...state.history, SqlHistoryEntry(sql: sql, result: result)],
    ));
  }

  void clearHistory() => emit(state.copyWith(history: const []));
}
