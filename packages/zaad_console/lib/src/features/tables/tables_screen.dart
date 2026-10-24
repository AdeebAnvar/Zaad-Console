import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../app/console_session_cubit.dart';
import '../../core/db/table_browser.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/pagination_bar.dart';
import '../../shared/widgets/responsive.dart';
import 'tables_cubit.dart';

class TablesScreen extends StatelessWidget {
  const TablesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    if (!context.watch<ConsoleSessionCubit>().state.hasDatabase) {
      return const EmptyState(message: 'Open a database first (Open panel).');
    }

    final cubit = context.read<TablesCubit>();
    final state = context.watch<TablesCubit>().state;

    return ResponsiveSplitView(
      resizable: true,
      initialListWidth: 260,
      showDetail: state.showDataOnCompact && state.selectedTable != null,
      onBack: cubit.showTableList,
      backLabel: 'Back to tables',
      list: _TableList(state: state, cubit: cubit),
      detail: _DataPanel(state: state, cubit: cubit),
    );
  }
}

class _TableList extends StatelessWidget {
  const _TableList({required this.state, required this.cubit});

  final TablesState state;
  final TablesCubit cubit;

  @override
  Widget build(BuildContext context) {
    final tables = state.tables;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: context.pagePadding.copyWith(bottom: 8),
          child: Row(
            children: [
              Text('Tables', style: Theme.of(context).textTheme.titleMedium),
              const Spacer(),
              IconButton(
                onPressed: state.loadingTables ? null : cubit.loadTables,
                icon: const Icon(Icons.refresh),
                tooltip: 'Refresh table list',
              ),
            ],
          ),
        ),
        if (state.loadingTables && tables.isEmpty)
          const Expanded(child: Center(child: CircularProgressIndicator())),
        Expanded(
          child: tables.isEmpty
              ? const EmptyState(message: 'No tables found.')
              : ListView.builder(
                  itemCount: tables.length,
                  itemBuilder: (context, i) {
                    final table = tables[i];
                    return ListTile(
                      selected: table.name == state.selectedTable,
                      dense: true,
                      title: Text(table.name, style: const TextStyle(fontFamily: 'monospace', fontSize: 13)),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${table.rowCount}',
                            style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                          ),
                          if (context.isCompact) const Icon(Icons.chevron_right, size: 18),
                        ],
                      ),
                      onTap: () => cubit.selectTable(table.name, showData: context.isCompact),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _DataPanel extends StatelessWidget {
  const _DataPanel({required this.state, required this.cubit});

  final TablesState state;
  final TablesCubit cubit;

  Widget _pagination(BuildContext context, TablePage page) {
    return Padding(
      padding: context.pagePadding.copyWith(top: 8, bottom: 8),
      child: PaginationBar(
        offset: page.offset,
        limit: page.limit,
        totalItems: page.totalRows,
        loading: state.loadingRows,
        onOffsetChanged: cubit.changePage,
        onPageSizeChanged: cubit.changePageSize,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (state.error != null) {
      return Center(
        child: Padding(
          padding: context.pagePadding,
          child: Text(state.error!, style: TextStyle(color: Colors.red.shade700)),
        ),
      );
    }

    if (state.loadingRows && state.page == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final page = state.page;
    final table = state.selectedTable;
    if (page == null || table == null) {
      return const EmptyState(message: 'Select a table to view rows.');
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: context.pagePadding.copyWith(bottom: 0),
          child: Text(
            table,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontFamily: 'monospace'),
          ),
        ),
        _pagination(context, page),
        if (state.loadingRows) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: page.rows.isEmpty
              ? const EmptyState(message: 'This table has no rows.')
              : SingleChildScrollView(
                  padding: context.pagePadding.copyWith(top: 0, bottom: 0),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: _TableDataGrid(columns: page.columns, rows: page.rows),
                  ),
                ),
        ),
        const Divider(height: 1),
        _pagination(context, page),
      ],
    );
  }
}

class _TableDataGrid extends StatelessWidget {
  const _TableDataGrid({required this.columns, required this.rows});

  final List<String> columns;
  final List<Map<String, Object?>> rows;

  static const _maxCellLength = 120;

  @override
  Widget build(BuildContext context) {
    return DataTable(
      headingRowColor: WidgetStateProperty.all(Colors.grey.shade100),
      columns: columns.map((c) => DataColumn(label: Text(c, style: const TextStyle(fontSize: 12)))).toList(),
      rows: rows
          .map(
            (row) => DataRow(
              cells: columns
                  .map(
                    (col) => DataCell(
                      SelectableText(
                        _formatCell(row[col]),
                        style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                      ),
                    ),
                  )
                  .toList(),
            ),
          )
          .toList(),
    );
  }

  static String _formatCell(Object? value) {
    if (value == null) return '';
    final text = value.toString();
    if (text.length <= _maxCellLength) return text;
    return '${text.substring(0, _maxCellLength)}…';
  }
}
