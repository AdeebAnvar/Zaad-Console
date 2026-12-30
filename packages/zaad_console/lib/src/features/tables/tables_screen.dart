import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../app/console_config.dart';
import '../../app/console_edit_cubit.dart';
import '../../app/console_session_cubit.dart';
import '../../core/db/table_browser.dart';
import '../../core/theme/zaad_tokens.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/pagination_bar.dart';
import '../../shared/widgets/responsive.dart';
import '../../shared/widgets/zaad_data_table.dart';
import 'tables_cubit.dart';

class TablesScreen extends StatelessWidget {
  const TablesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    if (!context.watch<ConsoleSessionCubit>().state.hasDatabase) {
      return const EmptyState(message: 'Open a database first (Open panel).');
    }

    final cubit = context.read<TablesCubit>();

    return BlocBuilder<TablesCubit, TablesState>(
      buildWhen: (previous, current) =>
          previous.showDataOnCompact != current.showDataOnCompact ||
          previous.selectedTable != current.selectedTable,
      builder: (context, state) {
        return ResponsiveSplitView(
          resizable: true,
          initialListWidth: 300,
          minListWidth: 220,
          showDetail: state.showDataOnCompact && state.selectedTable != null,
          onBack: cubit.showTableList,
          backLabel: 'Back to tables',
          list: _TableList(cubit: cubit),
          detail: _DataPanel(cubit: cubit),
        );
      },
    );
  }
}

class _TableList extends StatefulWidget {
  const _TableList({required this.cubit});

  final TablesCubit cubit;

  @override
  State<_TableList> createState() => _TableListState();
}

class _TableListState extends State<_TableList> {
  late final TextEditingController _search;

  @override
  void initState() {
    super.initState();
    _search = TextEditingController(text: widget.cubit.state.tableQuery);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = widget.cubit;
    return BlocBuilder<TablesCubit, TablesState>(
      buildWhen: (previous, current) =>
          previous.tables != current.tables ||
          previous.tableQuery != current.tableQuery ||
          previous.selectedTable != current.selectedTable ||
          previous.loadingTables != current.loadingTables,
      builder: (context, state) => _buildList(context, state, cubit),
    );
  }

  Widget _buildList(BuildContext context, TablesState state, TablesCubit cubit) {
    final tables = state.visibleTables;
    final scheme = Theme.of(context).colorScheme;
    final searching = state.tableQuery.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: context.pagePadding.copyWith(bottom: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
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
              const SizedBox(height: 8),
              TextField(
                controller: _search,
                onChanged: cubit.setTableQuery,
                decoration: InputDecoration(
                  hintText: 'Search tables…',
                  prefixIcon: const Icon(Icons.search, size: 20),
                  suffixIcon: searching
                      ? IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () {
                            _search.clear();
                            cubit.setTableQuery('');
                          },
                        )
                      : null,
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                searching
                    ? '${tables.length} of ${state.tables.length} tables'
                    : '${state.tables.length} tables',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
        if (state.loadingTables && state.tables.isEmpty)
          const Expanded(child: Center(child: CircularProgressIndicator()))
        else
          Expanded(
            child: tables.isEmpty
                ? EmptyState(
                    message: searching ? 'No tables match that search.' : 'No tables found.',
                    icon: searching ? Icons.search_off : Icons.table_chart_outlined,
                  )
                : GridView.builder(
                    padding: context.pagePadding.copyWith(top: 0),
                    gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: context.isCompact ? 220 : 280,
                      mainAxisExtent: 78,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                    ),
                    itemCount: tables.length,
                    itemBuilder: (context, i) {
                      final table = tables[i];
                      return _TableCard(
                        table: table,
                        selected: table.name == state.selectedTable,
                        onTap: () => cubit.selectTable(table.name, showData: context.isCompact),
                      );
                    },
                  ),
          ),
      ],
    );
  }
}

class _TableCard extends StatelessWidget {
  const _TableCard({
    required this.table,
    required this.selected,
    required this.onTap,
  });

  final TableSummary table;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Material(
      color: selected ? ZaadTokens.primaryLight : ZaadTokens.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(ZaadTokens.radiusSm),
        side: BorderSide(color: selected ? ZaadTokens.primary : ZaadTokens.line),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(ZaadTokens.radiusSm),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                table.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? ZaadTokens.primaryDark : scheme.onSurface,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                table.rowCount == 1 ? '1 row' : '${table.rowCount} rows',
                style: TextStyle(
                  fontSize: 12,
                  color: selected ? ZaadTokens.primary : scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DataPanel extends StatelessWidget {
  const _DataPanel({required this.cubit});

  final TablesCubit cubit;

  Widget _pagination(BuildContext context, TablesState state, TablePage page) {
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
    return BlocBuilder<TablesCubit, TablesState>(
      buildWhen: (previous, current) =>
          previous.page != current.page ||
          previous.selectedTable != current.selectedTable ||
          previous.loadingRows != current.loadingRows ||
          previous.error != current.error,
      builder: (context, state) => _buildBody(context, state),
    );
  }

  Widget _buildBody(BuildContext context, TablesState state) {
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
        _pagination(context, state, page),
        if (state.loadingRows) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: page.rows.isEmpty
              ? const EmptyState(message: 'This table has no rows.')
              : Padding(
                  padding: context.pagePadding.copyWith(top: 0, bottom: 4),
                  child: ZaadScrollableTable.fromMaps(
                    key: ValueKey('$table-${page.offset}-${page.limit}'),
                    columns: page.columns,
                    rows: page.rows,
                    onRowTap: context.watch<ConsoleEditCubit>().state.unlocked
                        ? (index) => _editRow(context, table, page.rows[index])
                        : null,
                  ),
                ),
        ),
        const Divider(height: 1),
        _pagination(context, state, page),
      ],
    );
  }

  Future<void> _editRow(
    BuildContext context,
    String table,
    Map<String, Object?> row,
  ) async {
    final config = context.read<ConsoleConfig>();
    if (config.protectedTables.contains(table)) {
      final typed = await showDialog<String>(
        context: context,
        builder: (ctx) {
          final controller = TextEditingController();
          return AlertDialog(
            title: Text('Protected table: $table'),
            content: TextField(
              controller: controller,
              decoration: InputDecoration(hintText: 'Type $table to confirm'),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, controller.text.trim()),
                child: const Text('Continue'),
              ),
            ],
          );
        },
      );
      if (typed != table || !context.mounted) return;
    }

    final controllers = {
      for (final entry in row.entries)
        entry.key: TextEditingController(text: entry.value?.toString() ?? ''),
    };
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Edit $table'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              children: [
                for (final entry in controllers.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: TextField(
                      controller: entry.value,
                      decoration: InputDecoration(labelText: entry.key, isDense: true),
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (saved != true || !context.mounted) {
      for (final c in controllers.values) {
        c.dispose();
      }
      return;
    }

    final values = <String, Object?>{
      for (final entry in controllers.entries)
        entry.key: _coerce(row[entry.key], entry.value.text),
    };
    for (final c in controllers.values) {
      c.dispose();
    }

    final error = await cubit.updateRow(values);
    if (!context.mounted) return;
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    await context.read<ConsoleEditCubit>().recordChange(
          action: 'update_row',
          table: table,
          before: row,
          after: values,
        );
  }

  Object? _coerce(Object? original, String text) {
    if (text.isEmpty) return null;
    if (original is int) return int.tryParse(text) ?? text;
    if (original is double) return double.tryParse(text) ?? text;
    if (original is num) return num.tryParse(text) ?? text;
    if (original is bool) {
      final lower = text.toLowerCase();
      if (lower == 'true' || lower == '1') return true;
      if (lower == 'false' || lower == '0') return false;
    }
    return text;
  }
}

