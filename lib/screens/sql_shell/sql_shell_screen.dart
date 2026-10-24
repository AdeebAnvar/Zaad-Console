import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../db/sql_runner.dart';
import '../../state/doctor_state.dart';
import '../../utils/platform_support.dart';
import '../../widgets/common.dart';
import '../../widgets/responsive.dart';

class _RunQueryIntent extends Intent {
  const _RunQueryIntent();
}

class SqlShellScreen extends StatefulWidget {
  const SqlShellScreen({super.key});

  @override
  State<SqlShellScreen> createState() => _SqlShellScreenState();
}

class _SqlShellScreenState extends State<SqlShellScreen> {
  final _input = TextEditingController();
  final _history = <_HistoryEntry>[];
  final _scroll = ScrollController();
  bool _running = false;

  static const _presets = <(String, String)>[
    ('Tables', "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name"),
    ('Orders (latest)', 'SELECT id, invoice_number, status, created_at FROM orders ORDER BY id DESC'),
    ('Order count', 'SELECT COUNT(*) AS total FROM orders'),
    ('Unapplied inbox', 'SELECT COUNT(*) AS pending FROM sync_inbox WHERE applied = 0'),
    ('Outbox pending', "SELECT COUNT(*) AS pending FROM sync_outbox WHERE status = 'pending'"),
  ];

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final db = context.read<DoctorState>().primaryDb;
    if (db == null || _running) return;

    final sql = _input.text;
    if (sql.trim().isEmpty) return;

    setState(() => _running = true);

    final result = SqlRunner.run(db, sql);
    setState(() {
      _history.add(_HistoryEntry(sql: sql, result: result));
      _running = false;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _usePreset(String sql) {
    _input.text = sql;
    _input.selection = TextSelection.collapsed(offset: sql.length);
  }

  void _clearHistory() => setState(() => _history.clear());

  @override
  Widget build(BuildContext context) {
    final state = context.watch<DoctorState>();
    if (!state.hasDatabase) {
      return const EmptyState(message: 'Open a database first (Open panel).');
    }

    return Shortcuts(
      shortcuts: {
        LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.enter): const _RunQueryIntent(),
        LogicalKeySet(LogicalKeyboardKey.meta, LogicalKeyboardKey.enter): const _RunQueryIntent(),
      },
      child: Actions(
        actions: {
          _RunQueryIntent: CallbackAction<_RunQueryIntent>(
            onInvoke: (_) {
              _run();
              return null;
            },
          ),
        },
        child: Focus(
          autofocus: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
        Padding(
          padding: context.pagePadding.copyWith(bottom: 8),
          child: context.isCompact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('SQL Shell', style: Theme.of(context).textTheme.titleLarge),
                    Text(
                      PlatformSupport.sqlRunHint,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.grey.shade600),
                    ),
                    if (_history.isNotEmpty)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          onPressed: _clearHistory,
                          icon: const Icon(Icons.delete_outline, size: 18),
                          label: const Text('Clear output'),
                        ),
                      ),
                  ],
                )
              : Row(
                  children: [
                    Text('SQL Shell', style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(width: 12),
                    Text(
                      PlatformSupport.sqlRunHint,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.grey.shade600),
                    ),
                    const Spacer(),
                    if (_history.isNotEmpty)
                      TextButton.icon(
                        onPressed: _clearHistory,
                        icon: const Icon(Icons.delete_outline, size: 18),
                        label: const Text('Clear output'),
                      ),
                  ],
                ),
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: context.pagePadding.left),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _presets
                .map(
                  (p) => ActionChip(
                    label: Text(p.$1),
                    onPressed: () => _usePreset(p.$2),
                  ),
                )
                .toList(),
          ),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: context.pagePadding.left),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.grey.shade400),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                  child: Text(
                    'sqlite>',
                    style: TextStyle(
                      color: Colors.green.shade700,
                      fontFamily: 'monospace',
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                TextField(
                  controller: _input,
                  maxLines: 12,
                  minLines: 4,
                  cursorColor: Colors.black,
                  style: const TextStyle(
                    color: Colors.black,
                    fontFamily: 'monospace',
                    fontSize: 13,
                    height: 1.45,
                  ),
                  decoration: const InputDecoration(
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 12),
                    hintText: 'SELECT * FROM orders LIMIT 10',
                    hintStyle: TextStyle(color: Color(0xFF9CA3AF)),
                  ),
                  onSubmitted: (_) => _run(),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: context.pagePadding.copyWith(top: 12, bottom: 8),
          child: ResponsiveToolbar(
            children: [
              FilledButton.icon(
                onPressed: _running ? null : _run,
                icon: _running
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.play_arrow, size: 18),
                label: const Text('Run'),
              ),
              OutlinedButton(
                onPressed: () => _input.clear(),
                child: const Text('Clear input'),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: _history.isEmpty
              ? const EmptyState(message: 'Run a query — results appear here.')
              : ListView.builder(
                  controller: _scroll,
                  padding: context.pagePadding,
                  itemCount: _history.length,
                  itemBuilder: (context, i) => _OutputBlock(entry: _history[i]),
                ),
        ),
      ],
          ),
        ),
      ),
    );
  }
}

class _HistoryEntry {
  const _HistoryEntry({required this.sql, required this.result});

  final String sql;
  final SqlRunResult result;
}

class _OutputBlock extends StatefulWidget {
  const _OutputBlock({required this.entry});

  final _HistoryEntry entry;

  @override
  State<_OutputBlock> createState() => _OutputBlockState();
}

class _OutputBlockState extends State<_OutputBlock> {
  bool _showFullSql = false;

  Future<void> _copy(String text, String label) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$label copied to clipboard')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final result = widget.entry.result;
    final sql = widget.entry.sql;
    final scheme = Theme.of(context).colorScheme;
    final mono = const TextStyle(fontFamily: 'monospace', fontSize: 12);
    final sqlPreview = sql.length > 280 && !_showFullSql ? '${sql.substring(0, 280)}…' : sql;

    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: SelectableText('> $sqlPreview', style: mono)),
                    _CopyOutputMenu(
                      sql: sql,
                      result: result,
                      onCopy: _copy,
                    ),
                  ],
                ),
                if (sql.length > 280)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => setState(() => _showFullSql = !_showFullSql),
                      child: Text(_showFullSql ? 'Show less' : 'Show full query'),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          if (result.error != null)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.errorContainer.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(10),
              ),
              child: SelectableText(
                result.error!,
                style: mono.copyWith(color: scheme.onErrorContainer, height: 1.4),
              ),
            )
          else if (result.message != null && result.rows.isEmpty)
            Row(
              children: [
                Expanded(
                  child: Text(result.message!, style: mono.copyWith(color: scheme.onSurfaceVariant)),
                ),
              ],
            )
          else ...[
            Text(result.message ?? '', style: mono.copyWith(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(context).height * 0.45,
                    ),
                    child: SingleChildScrollView(
                      child: _ResultTable(columns: result.columns, rows: result.rows),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CopyOutputMenu extends StatelessWidget {
  const _CopyOutputMenu({
    required this.sql,
    required this.result,
    required this.onCopy,
  });

  final String sql;
  final SqlRunResult result;
  final Future<void> Function(String text, String label) onCopy;

  @override
  Widget build(BuildContext context) {
    final hasRows = result.columns.isNotEmpty && result.rows.isNotEmpty;

    return PopupMenuButton<String>(
      tooltip: 'Copy output',
      icon: const Icon(Icons.copy_rounded, size: 18),
      itemBuilder: (_) => [
        if (hasRows)
          const PopupMenuItem(value: 'results', child: Text('Copy results (TSV)')),
        const PopupMenuItem(value: 'sql', child: Text('Copy SQL')),
        const PopupMenuItem(value: 'all', child: Text('Copy SQL + output')),
        if (result.error != null)
          const PopupMenuItem(value: 'error', child: Text('Copy error')),
      ],
      onSelected: (action) {
        switch (action) {
          case 'results':
            onCopy(SqlResultFormatter.toTsv(result), 'Results');
          case 'sql':
            onCopy(result.sql, 'SQL');
          case 'all':
            onCopy(SqlResultFormatter.toOutputBlock(sql, result), 'Output');
          case 'error':
            if (result.error != null) onCopy(result.error!, 'Error');
        }
      },
    );
  }
}

class _ResultTable extends StatelessWidget {
  const _ResultTable({required this.columns, required this.rows});

  final List<String> columns;
  final List<Map<String, Object?>> rows;

  static const _maxCell = 80;

  @override
  Widget build(BuildContext context) {
    return DataTable(
      headingRowColor: WidgetStateProperty.all(Theme.of(context).colorScheme.surfaceContainerHighest),
      columnSpacing: 20,
      columns: columns.map((c) => DataColumn(label: Text(c, style: const TextStyle(fontSize: 11)))).toList(),
      rows: rows
          .map(
            (row) => DataRow(
              cells: columns
                  .map(
                    (col) => DataCell(
                      SelectableText(
                        _cell(row[col]),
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

  static String _cell(Object? value) {
    if (value == null) return 'NULL';
    final text = value.toString();
    if (text.length <= _maxCell) return text;
    return '${text.substring(0, _maxCell)}…';
  }
}
