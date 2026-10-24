import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/db/pos_db.dart';
import '../../core/db/zaad_tables.dart';

class OrdersState {
  const OrdersState({
    this.query = '',
    this.results = const [],
    this.selected,
    this.searching = false,
    this.error,
    this.totalOrderCount,
  });

  final String query;
  final List<Map<String, Object?>> results;
  final Map<String, Object?>? selected;
  final bool searching;
  final String? error;
  final int? totalOrderCount;

  OrdersState copyWith({
    String? query,
    List<Map<String, Object?>>? results,
    Map<String, Object?>? Function()? selected,
    bool? searching,
    String? Function()? error,
    int? Function()? totalOrderCount,
  }) {
    return OrdersState(
      query: query ?? this.query,
      results: results ?? this.results,
      selected: selected != null ? selected() : this.selected,
      searching: searching ?? this.searching,
      error: error != null ? error() : this.error,
      totalOrderCount: totalOrderCount != null ? totalOrderCount() : this.totalOrderCount,
    );
  }
}

class OrdersCubit extends Cubit<OrdersState> {
  OrdersCubit(this._db) : super(const OrdersState()) {
    search('');
  }

  final PosDb _db;

  /// [clearSelection] is used on compact layouts where the detail pane
  /// replaces the list.
  Future<void> search(String query, {bool clearSelection = false}) async {
    emit(state.copyWith(
      query: query,
      searching: true,
      error: () => null,
      selected: clearSelection ? () => null : null,
    ));
    try {
      final rows = await _db.searchOrders(query);
      final total = query.trim().isEmpty
          ? _db.scalarInt('SELECT COUNT(*) FROM ${ZaadTables.orders}')
          : null;
      if (isClosed) return;
      emit(state.copyWith(results: rows, totalOrderCount: () => total, searching: false));
    } catch (e) {
      if (!isClosed) emit(state.copyWith(error: () => e.toString(), searching: false));
    }
  }

  Future<void> select(int orderId) async {
    final detail = await _db.orderDetail(orderId);
    if (!isClosed) emit(state.copyWith(selected: () => detail));
  }

  void clearSelection() => emit(state.copyWith(selected: () => null));
}
