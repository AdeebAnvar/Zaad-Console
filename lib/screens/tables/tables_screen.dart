import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../db/table_browser.dart';
import '../../state/doctor_state.dart';
import '../../widgets/common.dart';
import '../../widgets/pagination_bar.dart';
import '../../widgets/responsive.dart';

class TablesScreen extends StatefulWidget {
  const TablesScreen({super.key});

  @override
  State<TablesScreen> createState() => _TablesScreenState();
}

class _TablesScreenState extends State<TablesScreen> {
  int _pageSize = 100;

  List<TableSummary> _tables = [];
  String? _selectedTable;
  TablePage? _page;
  bool _loadingTables = false;
  bool _loadingRows = false;
  String? _error;
  bool _showDataOnCompact = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadTables());
  }

  Future<void> _loadTables() async {
    final db = context.read<DoctorState>().primaryDb;
    if (db == null) return;

    setState(() {
      _loadingTables = true;
      _error = null;
    });

    try {
      final tables = TableBrowser.listTables(db);
      setState(() => _tables = tables);
      if (_selectedTable == null && tables.isNotEmpty) {
        await _selectTable(tables.first.name, navigateOnCompact: false);
      }
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _loadingTables = false);
    }
  }

  Future<void> _selectTable(
    String name, {
    int offset = 0,
    bool navigateOnCompact = true,
  }) async {
    final db = context.read<DoctorState>().primaryDb;
    if (db == null) return;

    final tableChanged = _selectedTable != name;

    setState(() {
      _selectedTable = name;
      _loadingRows = true;
      _error = null;
      if (navigateOnCompact && context.isCompact) _showDataOnCompact = true;
    });

    try {
      final page = TableBrowser.loadPage(
        db,
        name,
        limit: _pageSize,
        offset: tableChanged ? 0 : offset,
      );
      setState(() => _page = page);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _loadingRows = false);
    }
  }

  void _changePage(int offset) {
    if (_selectedTable == null) return;
    _selectTable(_selectedTable!, offset: offset, navigateOnCompact: false);
  }

  void _changePageSize(int size) {
    setState(() => _pageSize = size);
    if (_selectedTable != null) {
      _selectTable(_selectedTable!, offset: 0, navigateOnCompact: false);
    }
  }

  Widget _buildPagination(BuildContext context, TablePage page) {
    return Padding(
      padding: context.pagePadding.copyWith(top: 8, bottom: 8),
      child: PaginationBar(
        offset: page.offset,
        limit: page.limit,
        totalItems: page.totalRows,
        loading: _loadingRows,
        onOffsetChanged: _changePage,
        onPageSizeChanged: _changePageSize,
      ),
    );
  }

  Widget _buildTableList(BuildContext context) {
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
                  onPressed: _loadingTables ? null : _loadTables,
                  icon: const Icon(Icons.refresh),
                  tooltip: 'Refresh table list',
                ),
              ],
            ),
          ),
          if (_loadingTables && _tables.isEmpty)
            const Expanded(child: Center(child: CircularProgressIndicator())),
          Expanded(
            child: _tables.isEmpty
                ? const EmptyState(message: 'No tables found.')
                : ListView.builder(
                    itemCount: _tables.length,
                    itemBuilder: (context, i) {
                      final table = _tables[i];
                      final selected = table.name == _selectedTable;
                      return ListTile(
                        selected: selected,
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
                        onTap: () => _selectTable(table.name),
                      );
                    },
                  ),
          ),
        ],
    );
  }

  Widget _buildDataPanel(BuildContext context) {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: context.pagePadding,
          child: Text(_error!, style: TextStyle(color: Colors.red.shade700)),
        ),
      );
    }

    if (_loadingRows && _page == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final page = _page;
    if (page == null || _selectedTable == null) {
      return const EmptyState(message: 'Select a table to view rows.');
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: context.pagePadding.copyWith(bottom: 0),
          child: Text(
            _selectedTable!,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontFamily: 'monospace'),
          ),
        ),
        _buildPagination(context, page),
        if (_loadingRows) const LinearProgressIndicator(minHeight: 2),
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
        _buildPagination(context, page),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<DoctorState>();
    if (!state.hasDatabase) {
      return const EmptyState(message: 'Open a database first (Open panel).');
    }

    return ResponsiveSplitView(
      resizable: true,
      initialListWidth: 260,
      showDetail: _showDataOnCompact && _selectedTable != null,
      onBack: () => setState(() => _showDataOnCompact = false),
      backLabel: 'Back to tables',
      list: _buildTableList(context),
      detail: _buildDataPanel(context),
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
