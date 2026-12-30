import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../app/console_config.dart';
import '../../core/db/diagnostic_queries.dart';
import '../../core/db/pos_db.dart';
import '../../core/db/table_compare.dart';
import '../../core/theme/zaad_tokens.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/responsive.dart';
import 'compare_report_exporter.dart';

class CompareTablesPanel extends StatefulWidget {
  const CompareTablesPanel({
    super.key,
    required this.result,
    required this.dbA,
    required this.dbB,
  });

  final CompareResult result;
  final PosDb dbA;
  final PosDb dbB;

  @override
  State<CompareTablesPanel> createState() => _CompareTablesPanelState();
}

class _CompareTablesPanelState extends State<CompareTablesPanel> {
  MatchScope _matchScope = MatchScope.auto;
  String? _customColumn;
  RowFilterMode _rowFilter = RowFilterMode.all;
  String _search = '';
  Set<CompareRowCategory> _categories = {
    CompareRowCategory.onlyA,
    CompareRowCategory.onlyB,
    CompareRowCategory.matched,
  };
  final Map<String, String> _perTableKey = {};
  bool _exporting = false;

  late List<TableCompareSection> _sections;

  TableCompareOptions get _options => TableCompareOptions(
        scope: _matchScope,
        customColumn: _customColumn,
        perTableKeyColumn: _perTableKey,
      );

  @override
  void initState() {
    super.initState();
    _sections = widget.result.tables;
  }

  void _setMatchScope(MatchScope scope) {
    setState(() {
      _matchScope = scope;
      _sections = TableCompare.compareAll(widget.dbA, widget.dbB, options: _options);
    });
  }

  CompareResult get _reportResult => widget.result.copyWithTables(_sections);

  Future<void> _copy(CompareReportFormat format) async {
    final content = CompareReportExporter.buildReport(
      result: _reportResult,
      options: _options,
      format: format,
    );
    await Clipboard.setData(ClipboardData(text: content));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          format == CompareReportFormat.json
              ? 'Compare report copied as JSON'
              : 'Compare report copied as text',
        ),
      ),
    );
  }

  Future<void> _export(CompareReportFormat format) async {
    final picker = context.read<ConsoleConfig>().filePicker;
    if (picker == null) return;
    setState(() => _exporting = true);
    try {
      final path = await CompareReportExporter.export(
        picker: picker,
        result: _reportResult,
        options: _options,
        format: format,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(path != null ? 'Saved to $path' : 'Export cancelled'),
        ),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _promptCustomColumn() async {
    final controller = TextEditingController(text: _customColumn ?? '');
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Custom match column'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            labelText: 'Column name',
            hintText: 'e.g. server_order_id',
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    if (value == null || !mounted) return;
    setState(() {
      _customColumn = value.isEmpty ? null : value;
      _matchScope = MatchScope.custom;
      _sections = TableCompare.compareAll(widget.dbA, widget.dbB, options: _options);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        _SummaryStrip(result: widget.result, sections: _sections),
        const SizedBox(height: 16),
        _CompareToolbar(
          matchScope: _matchScope,
          customColumn: _customColumn,
          rowFilter: _rowFilter,
          search: _search,
          categories: _categories,
          exporting: _exporting,
          onMatchScopeChanged: (scope) {
            if (scope == MatchScope.custom) {
              _promptCustomColumn();
              return;
            }
            _setMatchScope(scope);
          },
          onRowFilterChanged: (mode) => setState(() => _rowFilter = mode),
          onSearchChanged: (q) => setState(() => _search = q),
          onCategoryToggle: (cat) {
            setState(() {
              if (_categories.contains(cat)) {
                _categories = {..._categories}..remove(cat);
              } else {
                _categories = {..._categories, cat};
              }
            });
          },
          onCopyTxt: () => _copy(CompareReportFormat.txt),
          onCopyJson: () => _copy(CompareReportFormat.json),
          canSave: context.read<ConsoleConfig>().canPickFiles,
          onExportJson: () => _export(CompareReportFormat.json),
          onExportTxt: () => _export(CompareReportFormat.txt),
        ),
        const SizedBox(height: 16),
        Text(
          'All tables',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        Text(
          'Green = in both DBs. Orange = matched but column values differ. '
          'Use match scope for MAIN vs SUB (e.g. server_order_id).',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
        const SizedBox(height: 12),
        ..._sections.map(
          (section) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _TableCompareCard(
              section: section,
              dbA: widget.dbA,
              dbB: widget.dbB,
              leftLabel: widget.result.leftLabel,
              rightLabel: widget.result.rightLabel,
              rowFilter: _rowFilter,
              search: _search,
              categories: _categories,
              perTableKey: _perTableKey[section.tableName],
              onPerTableKeyChanged: (col) {
                setState(() {
                  if (col == null) {
                    _perTableKey.remove(section.tableName);
                  } else {
                    _perTableKey[section.tableName] = col;
                  }
                  _sections = TableCompare.compareAll(widget.dbA, widget.dbB, options: _options);
                });
              },
            ),
          ),
        ),
        if (widget.result.collidingServerOrderIds.isNotEmpty) ...[
          const SizedBox(height: 8),
          InfoCard(
            icon: Icons.warning_amber_rounded,
            title: 'server_order_id collisions',
            children: [DetailTable(rows: widget.result.collidingServerOrderIds)],
          ),
        ],
      ],
    );
  }
}

class _CompareToolbar extends StatelessWidget {
  const _CompareToolbar({
    required this.matchScope,
    required this.customColumn,
    required this.rowFilter,
    required this.search,
    required this.categories,
    required this.exporting,
    required this.onMatchScopeChanged,
    required this.onRowFilterChanged,
    required this.onSearchChanged,
    required this.onCategoryToggle,
    required this.onCopyTxt,
    required this.onCopyJson,
    required this.canSave,
    required this.onExportJson,
    required this.onExportTxt,
  });

  final MatchScope matchScope;
  final String? customColumn;
  final RowFilterMode rowFilter;
  final String search;
  final Set<CompareRowCategory> categories;
  final bool exporting;
  final ValueChanged<MatchScope> onMatchScopeChanged;
  final ValueChanged<RowFilterMode> onRowFilterChanged;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<CompareRowCategory> onCategoryToggle;
  final VoidCallback onCopyTxt;
  final VoidCallback onCopyJson;
  final bool canSave;
  final VoidCallback onExportJson;
  final VoidCallback onExportTxt;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 16,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Match rows by:', style: Theme.of(context).textTheme.labelLarge),
                    const SizedBox(width: 8),
                    DropdownButton<MatchScope>(
                      value: matchScope,
                      items: MatchScope.values
                          .map(
                            (s) => DropdownMenuItem(
                              value: s,
                              child: Text(
                                s == MatchScope.custom && customColumn != null
                                    ? 'Custom ($customColumn)'
                                    : s.label,
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) onMatchScopeChanged(v);
                      },
                    ),
                  ],
                ),
                IconButton(
                  tooltip: 'Copy compare report',
                  icon: const Icon(Icons.copy_rounded),
                  onPressed: onCopyTxt,
                ),
                PopupMenuButton<String>(
                  icon: exporting
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.download_rounded),
                  tooltip: 'Export compare report',
                  enabled: !exporting,
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'copy_txt', child: Text('Copy as text')),
                    const PopupMenuItem(value: 'copy_json', child: Text('Copy as JSON')),
                    if (canSave) ...[
                      const PopupMenuDivider(),
                      const PopupMenuItem(value: 'json', child: Text('Save compare_report.json')),
                      const PopupMenuItem(value: 'txt', child: Text('Save compare_report.txt')),
                    ],
                  ],
                  onSelected: (v) {
                    switch (v) {
                      case 'copy_txt':
                        onCopyTxt();
                      case 'copy_json':
                        onCopyJson();
                      case 'json':
                        onExportJson();
                      case 'txt':
                        onExportTxt();
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            SegmentedButton<RowFilterMode>(
              segments: RowFilterMode.values
                  .map((m) => ButtonSegment(value: m, label: Text(m.label, style: const TextStyle(fontSize: 12))))
                  .toList(),
              selected: {rowFilter},
              onSelectionChanged: (s) => onRowFilterChanged(s.first),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 240,
                  child: TextField(
                    decoration: InputDecoration(
                      hintText: 'Search id or invoice…',
                      prefixIcon: const Icon(Icons.search, size: 20),
                      isDense: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onChanged: onSearchChanged,
                  ),
                ),
                FilterChip(
                  label: const Text('Only A'),
                  selected: categories.contains(CompareRowCategory.onlyA),
                  onSelected: (_) => onCategoryToggle(CompareRowCategory.onlyA),
                ),
                FilterChip(
                  label: const Text('Only B'),
                  selected: categories.contains(CompareRowCategory.onlyB),
                  onSelected: (_) => onCategoryToggle(CompareRowCategory.onlyB),
                ),
                FilterChip(
                  label: const Text('Matched'),
                  selected: categories.contains(CompareRowCategory.matched),
                  onSelected: (_) => onCategoryToggle(CompareRowCategory.matched),
                ),
              ],
            ),
            if (rowFilter == RowFilterMode.differencesOnly)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Showing keys only on one side (missing rows).',
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SummaryStrip extends StatelessWidget {
  const _SummaryStrip({required this.result, required this.sections});

  final CompareResult result;
  final List<TableCompareSection> sections;

  @override
  Widget build(BuildContext context) {
    final totalDiffs = sections.fold<int>(0, (n, s) => n + s.diffCount);

    return InfoCard(
      icon: Icons.analytics_outlined,
      title: 'Summary',
      children: [
        InfoRow(
          label: 'Orders',
          value: '${result.leftOrderCount} (${result.leftLabel}) vs '
              '${result.rightOrderCount} (${result.rightLabel})',
        ),
        InfoRow(
          label: 'Active items',
          value: '${result.leftActiveItems} vs ${result.rightActiveItems}',
        ),
        InfoRow(label: 'Tables compared', value: '${sections.length}'),
        InfoRow(label: 'Matched rows with column diffs', value: '$totalDiffs'),
        if (result.collidingServerOrderIds.isNotEmpty)
          InfoRow(
            label: 'server_order_id collisions',
            value: '${result.collidingServerOrderIds.length}',
          ),
      ],
    );
  }
}

class _TableCompareCard extends StatefulWidget {
  const _TableCompareCard({
    required this.section,
    required this.dbA,
    required this.dbB,
    required this.leftLabel,
    required this.rightLabel,
    required this.rowFilter,
    required this.search,
    required this.categories,
    required this.perTableKey,
    required this.onPerTableKeyChanged,
  });

  final TableCompareSection section;
  final PosDb dbA;
  final PosDb dbB;
  final String leftLabel;
  final String rightLabel;
  final RowFilterMode rowFilter;
  final String search;
  final Set<CompareRowCategory> categories;
  final String? perTableKey;
  final ValueChanged<String?> onPerTableKeyChanged;

  @override
  State<_TableCompareCard> createState() => _TableCompareCardState();
}

class _TableCompareCardState extends State<_TableCompareCard> {
  static const _listHeight = 360.0;

  bool _rowsLoaded = false;
  final Map<String, Map<String, Object?>> _leftRows = {};
  final Map<String, Map<String, Object?>> _rightRows = {};
  final Set<String> _expandedKeys = {};

  TableCompareSection get section => widget.section;

  List<String> get _filteredLeftKeys => TableCompare.filterKeys(
        section.leftKeys,
        matchedKeys: section.matchedKeys,
        onlyLeft: section.onlyInLeft.toSet(),
        onlyRight: section.onlyInRight.toSet(),
        mode: widget.rowFilter,
        search: widget.search,
        categories: widget.categories,
      );

  List<String> get _filteredRightKeys => TableCompare.filterKeys(
        section.rightKeys,
        matchedKeys: section.matchedKeys,
        onlyLeft: section.onlyInLeft.toSet(),
        onlyRight: section.onlyInRight.toSet(),
        mode: widget.rowFilter,
        search: widget.search,
        categories: widget.categories,
      );

  @override
  void didUpdateWidget(covariant _TableCompareCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.section.keyColumn != widget.section.keyColumn ||
        oldWidget.section.tableName != widget.section.tableName) {
      _rowsLoaded = false;
      _leftRows.clear();
      _rightRows.clear();
      _expandedKeys.clear();
    }
    if (!_rowsLoaded) return;
    if (oldWidget.rowFilter == widget.rowFilter &&
        oldWidget.search == widget.search &&
        oldWidget.categories == widget.categories &&
        oldWidget.section.keyColumn == widget.section.keyColumn) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadRows();
    });
  }

  void _loadRows({bool markLoaded = false}) {
    if (!section.canCompareByKey) return;

    final keyCol = section.keyColumn!;
    _leftRows.clear();
    _rightRows.clear();

    if (section.existsInLeft) {
      for (final k in _filteredLeftKeys) {
        final row = TableCompare.rowByKey(widget.dbA, section.tableName, keyCol, k);
        if (row != null) _leftRows[k] = row;
      }
    }
    if (section.existsInRight) {
      for (final k in _filteredRightKeys) {
        final row = TableCompare.rowByKey(widget.dbB, section.tableName, keyCol, k);
        if (row != null) _rightRows[k] = row;
      }
    }
    if (mounted) {
      setState(() {
        if (markLoaded) _rowsLoaded = true;
      });
    }
  }

  void _onExpand(bool open) {
    if (!open) return;
    if (_rowsLoaded || !section.canCompareByKey) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _rowsLoaded) return;
      _loadRows(markLoaded: true);
    });
  }

  void _toggleKeyExpanded(String key) {
    setState(() {
      if (_expandedKeys.contains(key)) {
        _expandedKeys.remove(key);
      } else {
        _expandedKeys.add(key);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = section;
    final hasDiff = s.onlyInLeft.isNotEmpty || s.onlyInRight.isNotEmpty || s.diffCount > 0;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          onExpansionChanged: _onExpand,
          leading: Icon(
            hasDiff ? Icons.difference_outlined : Icons.check_circle_outline_rounded,
            color: hasDiff ? scheme.tertiary : const Color(0xFF059669),
          ),
          title: Text(
            s.tableName,
            style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w600),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                if (s.keyColumn != null)
                  _ChipLabel('key: ${s.keyColumn}', scheme.surfaceContainerHighest),
                _ChipLabel('A: ${s.leftCount}', scheme.primaryContainer),
                _ChipLabel('B: ${s.rightCount}', scheme.secondaryContainer),
                if (s.canCompareByKey) ...[
                  _ChipLabel('${s.matchCount} matched', const Color(0xFFD1FAE5)),
                  if (s.diffCount > 0)
                    _ChipLabel('${s.diffCount} value diffs', const Color(0xFFFFEDD5)),
                  if (s.onlyInLeft.isNotEmpty)
                    _ChipLabel('${s.onlyInLeft.length} only A', scheme.errorContainer.withValues(alpha: 0.5)),
                  if (s.onlyInRight.isNotEmpty)
                    _ChipLabel('${s.onlyInRight.length} only B', scheme.errorContainer.withValues(alpha: 0.5)),
                ] else
                  _ChipLabel('No key column', scheme.surfaceContainerHighest),
              ],
            ),
          ),
          children: [
            if (!s.canCompareByKey)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Cannot diff rows — no suitable key column.',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (s.columns.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          children: [
                            Text('Table key:', style: Theme.of(context).textTheme.labelMedium),
                            const SizedBox(width: 8),
                            DropdownButton<String?>(
                              value: widget.perTableKey ?? s.keyColumn,
                              items: [
                                for (final c in s.columns)
                                  DropdownMenuItem(value: c, child: Text(c)),
                              ],
                              onChanged: widget.onPerTableKeyChanged,
                            ),
                          ],
                        ),
                      ),
                    _MatchLegend(scheme: scheme),
                    const SizedBox(height: 12),
                    if (!_rowsLoaded)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else
                      context.isCompact
                          ? Column(
                              children: [
                                SizedBox(
                                  height: _listHeight,
                                  child: _KeyColumn(
                                    title: 'A · ${widget.leftLabel}',
                                    keys: _filteredLeftKeys,
                                    matchedKeys: s.matchedKeys,
                                    diffKeys: s.matchedWithDiffs,
                                    rows: _leftRows,
                                    oppositeRows: _rightRows,
                                    expandedKeys: _expandedKeys,
                                    onToggleExpand: _toggleKeyExpanded,
                                    sideLabel: 'A',
                                  ),
                                ),
                                const SizedBox(height: 12),
                                SizedBox(
                                  height: _listHeight,
                                  child: _KeyColumn(
                                    title: 'B · ${widget.rightLabel}',
                                    keys: _filteredRightKeys,
                                    matchedKeys: s.matchedKeys,
                                    diffKeys: s.matchedWithDiffs,
                                    rows: _rightRows,
                                    oppositeRows: _leftRows,
                                    expandedKeys: _expandedKeys,
                                    onToggleExpand: _toggleKeyExpanded,
                                    sideLabel: 'B',
                                  ),
                                ),
                              ],
                            )
                          : SizedBox(
                              height: _listHeight,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(
                                    child: _KeyColumn(
                                      title: 'A · ${widget.leftLabel}',
                                      keys: _filteredLeftKeys,
                                      matchedKeys: s.matchedKeys,
                                      diffKeys: s.matchedWithDiffs,
                                      rows: _leftRows,
                                      oppositeRows: _rightRows,
                                      expandedKeys: _expandedKeys,
                                      onToggleExpand: _toggleKeyExpanded,
                                      sideLabel: 'A',
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: _KeyColumn(
                                      title: 'B · ${widget.rightLabel}',
                                      keys: _filteredRightKeys,
                                      matchedKeys: s.matchedKeys,
                                      diffKeys: s.matchedWithDiffs,
                                      rows: _rightRows,
                                      oppositeRows: _leftRows,
                                      expandedKeys: _expandedKeys,
                                      onToggleExpand: _toggleKeyExpanded,
                                      sideLabel: 'B',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ChipLabel extends StatelessWidget {
  const _ChipLabel(this.text, this.color);

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(text, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500)),
    );
  }
}

class _MatchLegend extends StatelessWidget {
  const _MatchLegend({required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 16,
      children: [
        _legendItem(const Color(0xFFD1FAE5), 'In both databases'),
        _legendItem(const Color(0xFFFFEDD5), 'Matched, values differ'),
        _legendItem(scheme.surfaceContainerHighest, 'Only on this side'),
      ],
    );
  }

  Widget _legendItem(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: Colors.black12),
          ),
        ),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 12)),
      ],
    );
  }
}

class _KeyColumn extends StatelessWidget {
  const _KeyColumn({
    required this.title,
    required this.keys,
    required this.matchedKeys,
    required this.diffKeys,
    required this.rows,
    required this.oppositeRows,
    required this.expandedKeys,
    required this.onToggleExpand,
    required this.sideLabel,
  });

  final String title;
  final List<String> keys;
  final Set<String> matchedKeys;
  final Set<String> diffKeys;
  final Map<String, Map<String, Object?>> rows;
  final Map<String, Map<String, Object?>> oppositeRows;
  final Set<String> expandedKeys;
  final ValueChanged<String> onToggleExpand;
  final String sideLabel;

  static const _matchColor = Color(0xFFD1FAE5);
  static const _matchBorder = Color(0xFF059669);
  static const _diffColor = Color(0xFFFFEDD5);
  static const _diffBorder = Color(0xFFEA580C);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: Text(
              title,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: keys.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'No rows match filters',
                      style: TextStyle(color: scheme.onSurfaceVariant, fontStyle: FontStyle.italic),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    primary: false,
                    itemCount: keys.length,
                    itemBuilder: (context, i) => _buildKeyTile(context, keys[i], scheme),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildKeyTile(BuildContext context, String key, ColorScheme scheme) {
    final matched = matchedKeys.contains(key);
    final hasValueDiff = diffKeys.contains(key);
    final row = rows[key];
    final opposite = oppositeRows[key];
    final expanded = expandedKeys.contains(key);
    final changedCols = matched ? TableCompare.diffColumns(row, opposite).toSet() : <String>{};

    Color bg;
    Color border;
    if (matched && hasValueDiff) {
      bg = _diffColor;
      border = _diffBorder;
    } else if (matched) {
      bg = _matchColor;
      border = _matchBorder;
    } else {
      bg = scheme.surfaceContainerHighest.withValues(alpha: 0.35);
      border = Colors.transparent;
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: border == Colors.transparent ? Colors.transparent : border.withValues(alpha: 0.45),
          width: matched ? 1.5 : 0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: matched ? () => onToggleExpand(key) : null,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (matched)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Icon(
                            hasValueDiff ? Icons.warning_amber_rounded : Icons.link_rounded,
                            size: 16,
                            color: hasValueDiff ? _diffBorder : _matchBorder,
                          ),
                        ),
                      Expanded(
                        child: Text(
                          key,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 13,
                            fontWeight: matched ? FontWeight.w700 : FontWeight.w500,
                            color: matched
                                ? (hasValueDiff ? const Color(0xFF9A3412) : const Color(0xFF065F46))
                                : scheme.onSurface,
                          ),
                        ),
                      ),
                      if (matched)
                        Icon(
                          expanded ? Icons.expand_less : Icons.expand_more,
                          size: 18,
                          color: scheme.onSurfaceVariant,
                        ),
                    ],
                  ),
                  if (row != null && !expanded) ...[
                    const SizedBox(height: 4),
                    Text(
                      TableCompare.formatRowPreview(row),
                      style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant, height: 1.35),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (matched && expanded) _ColumnDiffTable(
            row: row,
            opposite: opposite,
            changedCols: changedCols,
            sideLabel: sideLabel,
          ),
        ],
      ),
    );
  }
}

class _ColumnDiffTable extends StatelessWidget {
  const _ColumnDiffTable({
    required this.row,
    required this.opposite,
    required this.changedCols,
    required this.sideLabel,
  });

  final Map<String, Object?>? row;
  final Map<String, Object?>? opposite;
  final Set<String> changedCols;
  final String sideLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final cols = {...?row?.keys, ...?opposite?.keys}.toList()..sort();

    return Container(
      margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Table(
        columnWidths: const {0: FixedColumnWidth(110), 1: FlexColumnWidth()},
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          TableRow(
            decoration: const BoxDecoration(color: ZaadTokens.primary),
            children: [
              _cell('Column', bold: true, scheme: scheme, header: true),
              _cell('$sideLabel value', bold: true, scheme: scheme, header: true),
            ],
          ),
          for (final col in cols)
            TableRow(
              children: [
                _cell(col, scheme: scheme, mono: true),
                _cell(
                  TableCompare.formatCellValue(row?[col]),
                  scheme: scheme,
                  highlight: changedCols.contains(col),
                  mono: true,
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _cell(
    String text, {
    required ColorScheme scheme,
    bool bold = false,
    bool highlight = false,
    bool mono = false,
    bool header = false,
  }) {
    return Container(
      color: highlight ? const Color(0xFFFFEDD5) : null,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: bold ? FontWeight.w600 : FontWeight.normal,
          fontFamily: mono ? 'monospace' : null,
          color: header
              ? Colors.white
              : highlight
                  ? const Color(0xFF9A3412)
                  : scheme.onSurface,
        ),
      ),
    );
  }
}

extension on CompareResult {
  CompareResult copyWithTables(List<TableCompareSection> tables) {
    return CompareResult(
      leftLabel: leftLabel,
      rightLabel: rightLabel,
      leftOrderCount: leftOrderCount,
      rightOrderCount: rightOrderCount,
      leftActiveItems: leftActiveItems,
      rightActiveItems: rightActiveItems,
      onlyInLeftItemIds: onlyInLeftItemIds,
      onlyInRightItemIds: onlyInRightItemIds,
      collidingServerOrderIds: collidingServerOrderIds,
      tables: tables,
    );
  }
}
