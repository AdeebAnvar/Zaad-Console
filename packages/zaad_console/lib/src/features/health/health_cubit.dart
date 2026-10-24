import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/db/diagnostic_queries.dart';
import '../../core/db/pos_db.dart';

class HealthState {
  const HealthState({this.health, this.loading = false, this.error});

  final HealthSummary? health;
  final bool loading;
  final String? error;
}

class HealthCubit extends Cubit<HealthState> {
  HealthCubit(this._db) : super(const HealthState()) {
    refresh();
  }

  final PosDb _db;

  Future<void> refresh() async {
    emit(HealthState(health: state.health, loading: true));
    try {
      final health = await _db.loadHealthSummary();
      if (!isClosed) emit(HealthState(health: health));
    } catch (e) {
      if (!isClosed) emit(HealthState(health: state.health, error: e.toString()));
    }
  }
}
