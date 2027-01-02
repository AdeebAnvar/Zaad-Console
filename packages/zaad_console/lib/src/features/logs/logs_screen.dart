import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../app/console_session_cubit.dart';
import '../../core/db/folder_resolver.dart';
import '../../shared/widgets/animated_landing.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/page_header.dart';
import '../../shared/widgets/responsive.dart';
import 'log_level_parser.dart';
import 'log_readable.dart';
import 'log_reader.dart';
import 'logs_cubit.dart';

class LogsScreen extends StatelessWidget {
  const LogsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    if (!context.watch<ConsoleSessionCubit>().state.hasDatabase) {
      return const EmptyState(message: 'Open a database first (Open panel).');
    }
    return const _LogsView();
  }
}

class _LogsView extends StatefulWidget {
  const _LogsView();

  @override
  State<_LogsView> createState() => _LogsViewState();
}

class _LogsViewState extends State<_LogsView> {
  late final LogsCubit _cubit = context.read<LogsCubit>();
  late final _searchController = TextEditingController(text: _cubit.state.keyword);
  final _scrollController = ScrollController();

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _selectLog(ZaadLogFile log) {
    _searchController.clear();
    _cubit.selectLog(log);
  }

  Future<void> _pickFromDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _cubit.state.fromDate ?? DateTime.now().subtract(const Duration(days: 1)),
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (picked != null) _cubit.setFromDate(picked);
  }

  Future<void> _pickToDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _cubit.state.toDate ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked != null) {
      _cubit.setToDate(DateTime(picked.year, picked.month, picked.day, 23, 59, 59));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<LogsCubit>().state;

    if (state.logFiles.isEmpty) {
      return const EmptyState(
        icon: Icons.description_outlined,
        message: 'No log files found in the ZaadPOS folder.\n\n'
            'Expected locations:\n'
            '• local/app.log (frontend)\n'
            '• local/push_sync.log (push)\n'
            '• local/pull_sync.log (pull)\n'
            '• C:\\POS\\logs\\hub-node.log (hub)',
      );
    }

    final selected = state.selectedLog;

    return ResponsiveSplitView(
        resizable: true,
        initialListWidth: 260,
        minListWidth: 200,
        minDetailWidth: 400,
        showDetail: selected != null,
        onBack: _cubit.deselect,
        backLabel: 'Log files',
        list: _LogFileList(
          logFiles: state.logFiles,
          selected: selected,
          onSelect: _selectLog,
        ),
        detail: selected == null
            ? const EmptyState(message: 'Select a log file to view its contents.')
            : _LogDetailPanel(
                log: selected,
                result: state.readResult,
                tailLines: state.tailLines,
                loading: state.loading,
                error: state.error,
                tailEnabled: state.tailEnabled,
                isSearchActive: state.isSearchActive,
                searchController: _searchController,
                scrollController: _scrollController,
                fromDate: state.fromDate,
                toDate: state.toDate,
                levelFilter: state.levelFilter,
                onSearch: () => _cubit.search(_searchController.text),
                onToggleTail: _cubit.toggleTail,
                onPickFromDate: _pickFromDate,
                onPickToDate: _pickToDate,
                onClearDates: _cubit.clearDates,
                onReload: _cubit.reload,
                onLevelFilterChanged: _cubit.setLevelFilter,
              ),
    );
  }
}

class _LogFileList extends StatefulWidget {
  const _LogFileList({
    required this.logFiles,
    required this.selected,
    required this.onSelect,
  });

  final List<ZaadLogFile> logFiles;
  final ZaadLogFile? selected;
  final ValueChanged<ZaadLogFile> onSelect;

  @override
  State<_LogFileList> createState() => _LogFileListState();
}

class _LogFileListState extends State<_LogFileList> {
  late Map<String, LogFileInfo?> _infoByPath = _readInfo(widget.logFiles);

  @override
  void didUpdateWidget(covariant _LogFileList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.logFiles != widget.logFiles) {
      _infoByPath = _readInfo(widget.logFiles);
    }
  }

  static Map<String, LogFileInfo?> _readInfo(List<ZaadLogFile> logFiles) {
    return {
      for (final log in logFiles)
        log.path: () {
          try {
            return LogReader.getInfo(log.path);
          } catch (_) {
            return null;
          }
        }(),
    };
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final logFiles = widget.logFiles;
    final selected = widget.selected;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AnimatedLanding(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: PageHeader(
              icon: Icons.description_outlined,
              title: 'Log Files',
              subtitle: _logSummary(logFiles),
            ),
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            itemCount: logFiles.length,
            itemBuilder: (context, i) {
              final log = logFiles[i];
              final isSelected = selected?.path == log.path;
              final info = _infoByPath[log.path];
              final showHeader = i == 0 || logFiles[i - 1].group != log.group;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (showHeader)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 10, 8, 4),
                      child: Text(
                        log.group.label,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: scheme.primary,
                        ),
                      ),
                    ),
                  Card(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  color: isSelected ? scheme.primaryContainer.withValues(alpha: 0.6) : null,
                  child: ListTile(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    leading: Icon(
                      Icons.text_snippet_outlined,
                      color: isSelected ? scheme.primary : scheme.onSurfaceVariant,
                    ),
                    title: Text(
                      log.label,
                      style: TextStyle(
                        fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                        fontSize: 13,
                      ),
                    ),
                    subtitle: Text(
                      [
                        log.definition,
                        if (info != null) '${formatBytes(info.sizeBytes)} • ${_formatDate(info.lastModified)}',
                      ].join('\n'),
                      style: const TextStyle(fontSize: 11),
                    ),
                    selected: isSelected,
                    onTap: () => widget.onSelect(log),
                  ),
                ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  static String _logSummary(List<ZaadLogFile> files) {
    final counts = <ZaadLogGroup, int>{};
    for (final file in files) {
      counts[file.group] = (counts[file.group] ?? 0) + 1;
    }
    return [
      '${files.length} file${files.length == 1 ? '' : 's'}',
      for (final group in ZaadLogGroup.values)
        if ((counts[group] ?? 0) > 0) '${group.label} ${counts[group]}',
    ].join(' · ');
  }

  static String _formatDate(DateTime dt) {
    return '${dt.year}-${_pad(dt.month)}-${_pad(dt.day)} ${_pad(dt.hour)}:${_pad(dt.minute)}';
  }

  static String _pad(int n) => n.toString().padLeft(2, '0');
}

class _LogDetailPanel extends StatelessWidget {
  const _LogDetailPanel({
    required this.log,
    required this.result,
    required this.tailLines,
    required this.loading,
    required this.error,
    required this.tailEnabled,
    required this.isSearchActive,
    required this.searchController,
    required this.scrollController,
    required this.fromDate,
    required this.toDate,
    required this.levelFilter,
    required this.onSearch,
    required this.onToggleTail,
    required this.onPickFromDate,
    required this.onPickToDate,
    required this.onClearDates,
    required this.onReload,
    required this.onLevelFilterChanged,
  });

  final ZaadLogFile log;
  final LogReadResult? result;
  final List<LogLine> tailLines;
  final bool loading;
  final String? error;
  final bool tailEnabled;
  final bool isSearchActive;
  final TextEditingController searchController;
  final ScrollController scrollController;
  final DateTime? fromDate;
  final DateTime? toDate;
  final LogLevelFilter levelFilter;
  final VoidCallback onSearch;
  final VoidCallback onToggleTail;
  final VoidCallback onPickFromDate;
  final VoidCallback onPickToDate;
  final VoidCallback onClearDates;
  final VoidCallback onReload;
  final ValueChanged<LogLevelFilter> onLevelFilterChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Toolbar
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          decoration: BoxDecoration(
            color: scheme.surface,
            border: Border(bottom: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.4))),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.text_snippet_outlined, size: 20, color: scheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          log.label,
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          log.definition,
                          style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  if (result != null)
                    Text(
                      '${result!.totalLines} lines${result!.truncated ? ' (showing ${result!.lines.length})' : ''}',
                      style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                    ),
                  const SizedBox(width: 8),
                  _TailToggle(enabled: tailEnabled, onToggle: onToggleTail),
                  const SizedBox(width: 4),
                  IconButton(
                    icon: const Icon(Icons.refresh_rounded, size: 20),
                    tooltip: 'Reload',
                    onPressed: onReload,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // Search bar
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: searchController,
                      style: const TextStyle(fontSize: 13),
                      decoration: InputDecoration(
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        hintText: 'Search by keyword...',
                        hintStyle: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant.withValues(alpha: 0.6)),
                        prefixIcon: const Icon(Icons.search, size: 18),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        suffixIcon: isSearchActive
                            ? IconButton(
                                icon: const Icon(Icons.clear, size: 16),
                                onPressed: () {
                                  searchController.clear();
                                  onSearch();
                                },
                              )
                            : null,
                      ),
                      onSubmitted: (_) => onSearch(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonalIcon(
                    onPressed: onSearch,
                    icon: const Icon(Icons.filter_list, size: 16),
                    label: const Text('Filter', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              // Level filter + date range row
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _LevelFilterChips(
                    current: levelFilter,
                    onChanged: onLevelFilterChanged,
                  ),
                  const SizedBox(width: 4),
                  ActionChip(
                    avatar: const Icon(Icons.calendar_today, size: 14),
                    label: Text(
                      fromDate != null ? 'From: ${_fmtDate(fromDate!)}' : 'From date',
                      style: const TextStyle(fontSize: 11),
                    ),
                    onPressed: onPickFromDate,
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.calendar_today, size: 14),
                    label: Text(
                      toDate != null ? 'To: ${_fmtDate(toDate!)}' : 'To date',
                      style: const TextStyle(fontSize: 11),
                    ),
                    onPressed: onPickToDate,
                  ),
                  if (fromDate != null || toDate != null)
                    ActionChip(
                      avatar: const Icon(Icons.clear, size: 14),
                      label: const Text('Clear dates', style: TextStyle(fontSize: 11)),
                      onPressed: onClearDates,
                    ),
                ],
              ),
            ],
          ),
        ),

        // Content
        Expanded(
          child: _buildContent(context),
        ),
      ],
    );
  }

  Widget _buildContent(BuildContext context) {
    if (loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (error != null) {
      return EmptyState(icon: Icons.error_outline, message: error!);
    }

    final allLines = <LogLine>[
      ...?result?.lines,
      ...tailLines,
    ];

    // Apply level filter
    final lines = levelFilter == LogLevelFilter.all
        ? allLines
        : allLines.where((l) => levelFilter.accepts(l.level)).toList();

    if (allLines.isEmpty) {
      return const EmptyState(
        icon: Icons.text_snippet_outlined,
        message: 'Log file is empty.',
      );
    }

    if (lines.isEmpty) {
      return EmptyState(
        icon: Icons.filter_alt_outlined,
        message: 'No lines match the "${levelFilter.label}" filter.\n'
            'Try selecting "All" to see all log entries.',
      );
    }

    final scheme = Theme.of(context).colorScheme;
    final keyword = searchController.text.trim().toLowerCase();
    final lastLoadedLine = result?.lines.isNotEmpty == true ? result!.lines.last.lineNumber : 0;
    final newestFirst = !isSearchActive;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Summary bar when filtering
        if (levelFilter != LogLevelFilter.all)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            color: scheme.primaryContainer.withValues(alpha: 0.3),
            child: Text(
              'Showing ${lines.length} of ${allLines.length} lines (${levelFilter.label})',
              style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
            ),
          ),
        Expanded(
          child: ListView.builder(
            controller: scrollController,
            reverse: newestFirst,
            padding: const EdgeInsets.all(12),
            itemCount: lines.length,
            itemBuilder: (context, i) {
              final index = newestFirst ? lines.length - 1 - i : i;
              final line = lines[index];

              return _LogLineWidget(
                line: line,
                highlight: keyword.isNotEmpty ? keyword : null,
                isTail: !isSearchActive && line.lineNumber > lastLoadedLine,
                scheme: scheme,
              );
            },
          ),
        ),
      ],
    );
  }

  static String _fmtDate(DateTime dt) =>
      '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
}

/// Segmented filter chips for log level filtering.
class _LevelFilterChips extends StatelessWidget {
  const _LevelFilterChips({required this.current, required this.onChanged});

  final LogLevelFilter current;
  final ValueChanged<LogLevelFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return SegmentedButton<LogLevelFilter>(
      segments: [
        for (final filter in LogLevelFilter.values)
          ButtonSegment(
            value: filter,
            label: Text(filter.label, style: const TextStyle(fontSize: 11)),
            icon: switch (filter) {
              LogLevelFilter.all => const Icon(Icons.list, size: 14),
              LogLevelFilter.warningsAndAbove => const Icon(Icons.warning_amber, size: 14),
              LogLevelFilter.errorsOnly => const Icon(Icons.error_outline, size: 14),
            },
          ),
      ],
      selected: {current},
      onSelectionChanged: (s) => onChanged(s.first),
      style: ButtonStyle(
        visualDensity: VisualDensity.compact,
        padding: WidgetStatePropertyAll(const EdgeInsets.symmetric(horizontal: 8)),
        textStyle: WidgetStatePropertyAll(TextStyle(fontSize: 11, color: scheme.onSurface)),
      ),
      showSelectedIcon: false,
    );
  }
}

class _TailToggle extends StatelessWidget {
  const _TailToggle({required this.enabled, required this.onToggle});

  final bool enabled;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Tooltip(
      message: enabled ? 'Stop live tail' : 'Start live tail (auto-follow)',
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onToggle,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: enabled ? scheme.primary.withValues(alpha: 0.12) : scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: enabled ? scheme.primary.withValues(alpha: 0.4) : scheme.outlineVariant,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (enabled)
                _PulsingDot(color: scheme.primary)
              else
                Icon(Icons.play_arrow_rounded, size: 14, color: scheme.onSurfaceVariant),
              const SizedBox(width: 4),
              Text(
                enabled ? 'Tailing' : 'Tail',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: enabled ? scheme.primary : scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PulsingDot extends StatefulWidget {
  const _PulsingDot({required this.color});

  final Color color;

  @override
  State<_PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<_PulsingDot> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (_, _) => Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: widget.color.withValues(alpha: 0.4 + _controller.value * 0.6),
        ),
      ),
    );
  }
}

class _LogLineWidget extends StatelessWidget {
  const _LogLineWidget({
    required this.line,
    required this.scheme,
    this.highlight,
    this.isTail = false,
  });

  final LogLine line;
  final String? highlight;
  final bool isTail;
  final ColorScheme scheme;

  static const _errorColor = Color(0xFFDC2626);
  static const _errorBgColor = Color(0x14DC2626);
  static const _warnColor = Color(0xFFD97706);
  static const _warnBgColor = Color(0x14D97706);

  @override
  Widget build(BuildContext context) {
    final isError = line.level == LogLevel.error;
    final isWarn = line.level == LogLevel.warn;

    return Container(
      margin: const EdgeInsets.only(bottom: 1),
      padding: isError || isWarn
          ? const EdgeInsets.symmetric(vertical: 1, horizontal: 4)
          : EdgeInsets.zero,
      decoration: BoxDecoration(
        color: isError
            ? _errorBgColor
            : isWarn
                ? _warnBgColor
                : null,
        borderRadius: isError || isWarn ? BorderRadius.circular(3) : null,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Line number
          SizedBox(
            width: 52,
            child: Text(
              '${line.lineNumber}',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 11,
                color: isError
                    ? _errorColor.withValues(alpha: 0.7)
                    : isWarn
                        ? _warnColor.withValues(alpha: 0.7)
                        : scheme.onSurfaceVariant.withValues(alpha: 0.5),
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Level indicator
          if (isError)
            Container(
              width: 4,
              height: 14,
              margin: const EdgeInsets.only(right: 6, top: 2),
              decoration: BoxDecoration(
                color: _errorColor,
                borderRadius: BorderRadius.circular(2),
              ),
            )
          else if (isWarn)
            Container(
              width: 4,
              height: 14,
              margin: const EdgeInsets.only(right: 6, top: 2),
              decoration: BoxDecoration(
                color: _warnColor,
                borderRadius: BorderRadius.circular(2),
              ),
            )
          else if (isTail)
            Container(
              width: 4,
              height: 14,
              margin: const EdgeInsets.only(right: 6, top: 2),
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          // Line text
          Expanded(
            child: SelectableText.rich(
              _buildTextSpan(displayLogLine(line)),
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                height: 1.5,
                color: _lineColor(),
                fontWeight: isError ? FontWeight.w700 : FontWeight.normal,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Color _lineColor() {
    switch (line.level) {
      case LogLevel.error:
        return _errorColor;
      case LogLevel.warn:
        return _warnColor;
      case LogLevel.debug:
        return scheme.onSurfaceVariant.withValues(alpha: 0.6);
      case LogLevel.info:
      case LogLevel.unknown:
        if (isTail) return scheme.primary;
        return scheme.onSurface;
    }
  }

  TextSpan _buildTextSpan(String text) {
    if (highlight == null || highlight!.isEmpty) {
      return TextSpan(text: text);
    }

    final spans = <TextSpan>[];
    final lower = text.toLowerCase();
    var start = 0;

    while (true) {
      final idx = lower.indexOf(highlight!, start);
      if (idx == -1) {
        spans.add(TextSpan(text: text.substring(start)));
        break;
      }
      if (idx > start) {
        spans.add(TextSpan(text: text.substring(start, idx)));
      }
      spans.add(TextSpan(
        text: text.substring(idx, idx + highlight!.length),
        style: const TextStyle(
          backgroundColor: Color(0x44FFEB3B),
          fontWeight: FontWeight.w700,
        ),
      ));
      start = idx + highlight!.length;
    }

    return TextSpan(children: spans);
  }
}
