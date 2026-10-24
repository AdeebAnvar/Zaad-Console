import 'dart:async';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../services/folder_resolver.dart';
import '../../services/log_level_parser.dart';
import '../../services/log_reader.dart';
import '../../state/doctor_state.dart';
import '../../widgets/animated_landing.dart';
import '../../widgets/common.dart';
import '../../widgets/page_header.dart';
import '../../widgets/responsive.dart';

class LogsScreen extends StatefulWidget {
  const LogsScreen({super.key});

  @override
  State<LogsScreen> createState() => _LogsScreenState();
}

class _LogsScreenState extends State<LogsScreen> {
  ZaadLogFile? _selectedLog;
  LogReadResult? _readResult;
  bool _loading = false;
  String? _error;

  // Search/filter state
  final _searchController = TextEditingController();
  DateTime? _fromDate;
  DateTime? _toDate;
  bool _isSearchActive = false;

  // Level filter
  LogLevelFilter _levelFilter = LogLevelFilter.all;

  // Tail state
  bool _tailEnabled = false;
  StreamSubscription<List<LogLine>>? _tailSub;
  final _tailLines = <LogLine>[];

  final _scrollController = ScrollController();

  /// Returns the appropriate level parser for the currently selected log file.
  LogLevel Function(String)? get _levelParser {
    final log = _selectedLog;
    if (log == null) return null;
    return LogLevelParser.parserForFile(p.basename(log.path));
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    _tailSub?.cancel();
    super.dispose();
  }

  void _selectLog(ZaadLogFile log) {
    _stopTail();
    setState(() {
      _selectedLog = log;
      _isSearchActive = false;
      _searchController.clear();
      _fromDate = null;
      _toDate = null;
      _error = null;
      _levelFilter = LogLevelFilter.all;
    });
    _loadLog(log);
  }

  Future<void> _loadLog(ZaadLogFile log) async {
    setState(() => _loading = true);
    try {
      final result = LogReader.read(
        log.path,
        maxLines: 2000,
        fromEnd: true,
        levelParser: _levelParser,
      );
      setState(() {
        _readResult = result;
        _loading = false;
      });
      _scrollToBottom();
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _runSearch() {
    final log = _selectedLog;
    if (log == null) return;
    _stopTail();

    final keyword = _searchController.text.trim();
    if (keyword.isEmpty && _fromDate == null && _toDate == null) {
      setState(() => _isSearchActive = false);
      _loadLog(log);
      return;
    }

    setState(() {
      _isSearchActive = true;
      _loading = true;
    });

    try {
      final result = LogReader.search(
        log.path,
        keyword: keyword.isEmpty ? null : keyword,
        from: _fromDate,
        to: _toDate,
        maxResults: 2000,
        levelParser: _levelParser,
      );
      setState(() {
        _readResult = result;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _setLevelFilter(LogLevelFilter filter) {
    setState(() => _levelFilter = filter);
  }

  void _toggleTail() {
    if (_tailEnabled) {
      _stopTail();
    } else {
      _startTail();
    }
  }

  void _startTail() {
    final log = _selectedLog;
    if (log == null) return;

    setState(() {
      _tailEnabled = true;
      _tailLines.clear();
    });

    _tailSub = LogReader.tail(log.path, levelParser: _levelParser).listen((newLines) {
      setState(() => _tailLines.addAll(newLines));
      _scrollToBottom();
    });
  }

  void _stopTail() {
    _tailSub?.cancel();
    _tailSub = null;
    setState(() => _tailEnabled = false);
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _pickFromDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _fromDate ?? DateTime.now().subtract(const Duration(days: 1)),
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      setState(() => _fromDate = picked);
    }
  }

  Future<void> _pickToDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _toDate ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked != null) {
      setState(() => _toDate = DateTime(picked.year, picked.month, picked.day, 23, 59, 59));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<DoctorState>();
    if (!state.hasDatabase) {
      return const EmptyState(message: 'Open a database first (Open panel).');
    }

    final logFiles = state.folderPaths?.logFiles ?? [];
    if (logFiles.isEmpty) {
      return const EmptyState(
        icon: Icons.description_outlined,
        message: 'No log files found in the ZaadPOS folder.\n\n'
            'Expected locations:\n'
            '• server/logs/hub-node.log\n'
            '• local/day_closing_reconcile.log\n'
            '• local/app.log',
      );
    }

    return ResponsiveSplitView(
      resizable: true,
      initialListWidth: 260,
      minListWidth: 200,
      minDetailWidth: 400,
      showDetail: _selectedLog != null,
      onBack: () => setState(() => _selectedLog = null),
      backLabel: 'Log files',
      list: _LogFileList(
        logFiles: logFiles,
        selected: _selectedLog,
        onSelect: _selectLog,
      ),
      detail: _selectedLog == null
          ? const EmptyState(message: 'Select a log file to view its contents.')
          : _LogDetailPanel(
              log: _selectedLog!,
              result: _readResult,
              tailLines: _tailLines,
              loading: _loading,
              error: _error,
              tailEnabled: _tailEnabled,
              isSearchActive: _isSearchActive,
              searchController: _searchController,
              scrollController: _scrollController,
              fromDate: _fromDate,
              toDate: _toDate,
              levelFilter: _levelFilter,
              onSearch: _runSearch,
              onToggleTail: _toggleTail,
              onPickFromDate: _pickFromDate,
              onPickToDate: _pickToDate,
              onClearDates: () => setState(() {
                _fromDate = null;
                _toDate = null;
              }),
              onReload: () => _loadLog(_selectedLog!),
              onLevelFilterChanged: _setLevelFilter,
            ),
    );
  }
}

class _LogFileList extends StatelessWidget {
  const _LogFileList({
    required this.logFiles,
    required this.selected,
    required this.onSelect,
  });

  final List<ZaadLogFile> logFiles;
  final ZaadLogFile? selected;
  final ValueChanged<ZaadLogFile> onSelect;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AnimatedLanding(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: PageHeader(
              icon: Icons.description_outlined,
              title: 'Log Files',
              subtitle: '${logFiles.length} file${logFiles.length == 1 ? '' : 's'} found',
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

              LogFileInfo? info;
              try {
                info = LogReader.getInfo(log.path);
              } catch (_) {}

              return AnimatedLanding(
                delay: Duration(milliseconds: 60 * i),
                child: Card(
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
                    subtitle: info != null
                        ? Text(
                            '${formatBytes(info.sizeBytes)} • ${_formatDate(info.lastModified)}',
                            style: const TextStyle(fontSize: 11),
                          )
                        : null,
                    selected: isSelected,
                    onTap: () => onSelect(log),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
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
                    child: Text(
                      log.label,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                      overflow: TextOverflow.ellipsis,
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
    final resultLineCount = result?.lines.length ?? 0;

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
          child: SelectionArea(
            child: ListView.builder(
              controller: scrollController,
              padding: const EdgeInsets.all(12),
              itemCount: lines.length,
              itemBuilder: (context, i) {
                final line = lines[i];
                final isTail = allLines.indexOf(line) >= resultLineCount;

                return _LogLineWidget(
                  line: line,
                  highlight: keyword.isNotEmpty ? keyword : null,
                  isTail: isTail,
                  scheme: scheme,
                );
              },
            ),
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
            child: Text.rich(
              _buildTextSpan(line.text),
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
