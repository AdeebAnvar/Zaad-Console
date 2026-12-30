import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/db/pos_db.dart';
import '../../core/db/table_browser.dart';

class TablesState {
  const TablesState({
    this.tables = const [],
    this.selectedTable,
    this.page,
    this.pageSize = 50,
    this.loadingTables = false,
    this.loadingRows = false,
    this.error,
    this.showDataOnCompact = false,
    this.tableQuery = '',
  });

  final List<TableSummary> tables;
  final String? selectedTable;
  final TablePage? page;
  final int pageSize;
  final bool loadingTables;
  final bool loadingRows;
  final String? error;
  final bool showDataOnCompact;
  final String tableQuery;

  List<TableSummary> get visibleTables {
    final query = tableQuery.trim().toLowerCase();
    if (query.isEmpty) return tables;
    return tables.where((table) => table.name.toLowerCase().contains(query)).toList();
  }

  TablesState copyWith({
    List<TableSummary>? tables,
    String? selectedTable,
    TablePage? page,
    int? pageSize,
    bool? loadingTables,
    bool? loadingRows,
    String? Function()? error,
    bool? showDataOnCompact,
    String? tableQuery,
  }) {
    return TablesState(
      tables: tables ?? this.tables,
      selectedTable: selectedTable ?? this.selectedTable,
      page: page ?? this.page,
      pageSize: pageSize ?? this.pageSize,
      loadingTables: loadingTables ?? this.loadingTables,
      loadingRows: loadingRows ?? this.loadingRows,
      error: error != null ? error() : this.error,
      showDataOnCompact: showDataOnCompact ?? this.showDataOnCompact,
      tableQuery: tableQuery ?? this.tableQuery,
    );
  }
}

class TablesCubit extends Cubit<TablesState> {
  TablesCubit(this._db) : super(const TablesState()) {
    loadTables();
  }

  final PosDb _db;

  Future<void> loadTables() async {
    emit(state.copyWith(loadingTables: true, error: () => null));
    try {
      final tables = TableBrowser.listTables(_db);
      emit(state.copyWith(tables: tables, loadingTables: false));
      if (state.selectedTable == null && tables.isNotEmpty) {
        await selectTable(tables.first.name);
      }
    } catch (e) {
      emit(state.copyWith(error: () => e.toString(), loadingTables: false));
    }
  }

  /// [showData] switches compact layouts from the table list to the rows.
  Future<void> selectTable(String name, {int offset = 0, bool showData = false}) async {
    final tableChanged = state.selectedTable != name;
    emit(state.copyWith(
      selectedTable: name,
      loadingRows: true,
      error: () => null,
      showDataOnCompact: showData ? true : null,
    ));
    try {
      final page = TableBrowser.loadPage(
        _db,
        name,
        limit: state.pageSize,
        offset: tableChanged ? 0 : offset,
      );
      emit(state.copyWith(page: page, loadingRows: false));
    } catch (e) {
      emit(state.copyWith(error: () => e.toString(), loadingRows: false));
    }
  }

  void changePage(int offset) {
    final table = state.selectedTable;
    if (table != null) selectTable(table, offset: offset);
  }

  void changePageSize(int size) {
    emit(state.copyWith(pageSize: size));
    final table = state.selectedTable;
    if (table != null) selectTable(table);
  }

  void showTableList() => emit(state.copyWith(showDataOnCompact: false));

  void setTableQuery(String query) => emit(state.copyWith(tableQuery: query));

  Future<String?> updateRow(Map<String, Object?> values) async {
    final table = state.selectedTable;
    final page = state.page;
    if (table == null || page == null) return 'No table selected.';
    final keyColumn = page.columns.contains('id') ? 'id' : page.columns.first;
    try {
      TableBrowser.updateRow(
        _db,
        table,
        values,
        keyColumn: keyColumn,
        keyValue: values[keyColumn],
      );
      await selectTable(table, offset: page.offset);
      return null;
    } catch (e) {
      return e.toString();
    }
  }
}
