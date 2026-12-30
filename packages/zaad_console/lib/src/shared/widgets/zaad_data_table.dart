import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/zaad_tokens.dart';

/// Thematic data grid used anywhere the console shows tabular rows.
///
/// Rows are virtualized so wide POS tables stay responsive while paging.
class ZaadScrollableTable extends StatefulWidget {
  const ZaadScrollableTable({
    super.key,
    required this.columns,
    required this.rows,
    this.maxCellLength = 120,
    this.nullLabel = '',
    this.expand = true,
    this.maxHeight,
    this.onRowTap,
  });

  final List<String> columns;
  final List<List<String>> rows;
  final int maxCellLength;
  final String nullLabel;
  final bool expand;
  final double? maxHeight;
  final ValueChanged<int>? onRowTap;

  factory ZaadScrollableTable.fromMaps({
    Key? key,
    required List<String> columns,
    required List<Map<String, Object?>> rows,
    int maxCellLength = 120,
    String nullLabel = '',
    bool expand = true,
    double? maxHeight,
    ValueChanged<int>? onRowTap,
  }) {
    return ZaadScrollableTable(
      key: key,
      columns: columns,
      rows: [
        for (final row in rows)
          [for (final column in columns) _stringify(row[column], nullLabel)],
      ],
      maxCellLength: maxCellLength,
      nullLabel: nullLabel,
      expand: expand,
      maxHeight: maxHeight,
      onRowTap: onRowTap,
    );
  }

  static String _stringify(Object? value, String nullLabel) {
    if (value == null) return nullLabel;
    return value.toString();
  }

  @override
  State<ZaadScrollableTable> createState() => _ZaadScrollableTableState();
}

class _ZaadScrollableTableState extends State<ZaadScrollableTable> {
  static const _headerHeight = 44.0;
  static const _rowHeight = 40.0;
  static const _headerStyle = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    color: Colors.white,
    fontFamily: ZaadTokens.fontFamily,
  );
  static const _cellStyle = TextStyle(
    fontFamily: 'monospace',
    fontSize: 12,
    color: ZaadTokens.text,
  );

  final _horizontal = ScrollController();
  final _vertical = ScrollController();
  List<double> _columnWidths = const [];
  double _tableWidth = 0;
  TextScaler _textScaler = TextScaler.noScaling;
  TextStyle? _defaultStyle;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _textScaler = MediaQuery.textScalerOf(context);
    _defaultStyle = DefaultTextStyle.of(context).style;
    _measure();
  }

  @override
  void didUpdateWidget(covariant ZaadScrollableTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.columns != widget.columns ||
        oldWidget.rows != widget.rows ||
        oldWidget.maxCellLength != widget.maxCellLength) {
      _measure();
    }
  }

  @override
  void dispose() {
    _horizontal.dispose();
    _vertical.dispose();
    super.dispose();
  }

  void _measure() {
    _columnWidths = [
      for (var c = 0; c < widget.columns.length; c++) _widthForColumn(c),
    ];
    _tableWidth = _columnWidths.fold<double>(0, (sum, width) => sum + width);
  }

  double _widthForColumn(int column) {
    var maxWidth = _textWidth(widget.columns[column], _headerStyle);
    for (final row in widget.rows) {
      final value = column < row.length ? row[column] : '';
      maxWidth = math.max(maxWidth, _textWidth(_displayValue(value), _cellStyle));
    }
    return (maxWidth + 40).clamp(88.0, 480.0);
  }

  String _displayValue(String value) {
    if (value.length <= widget.maxCellLength) return value;
    return '${value.substring(0, widget.maxCellLength)}…';
  }

  double _textWidth(String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: (_defaultStyle ?? const TextStyle()).merge(style)),
      maxLines: 1,
      textDirection: TextDirection.ltr,
      textScaler: _textScaler,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportWidth = constraints.maxWidth;
        final canScrollSideways = _tableWidth > viewportWidth + 1;
        final table = ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(
            dragDevices: {
              PointerDeviceKind.touch,
              PointerDeviceKind.mouse,
              PointerDeviceKind.trackpad,
              PointerDeviceKind.stylus,
            },
          ),
          child: widget.expand
              ? _buildViewport(
                  viewportWidth: viewportWidth,
                  viewportHeight: constraints.maxHeight,
                  canScrollSideways: canScrollSideways,
                )
              : ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: widget.maxHeight ?? 360),
                  child: _buildViewport(
                    viewportWidth: viewportWidth,
                    viewportHeight: math.min(
                      widget.maxHeight ?? 360,
                      _headerHeight + math.max(widget.rows.length, 1) * _rowHeight,
                    ),
                    canScrollSideways: canScrollSideways,
                    shrinkWrap: true,
                  ),
                ),
        );

        return DecoratedBox(
          decoration: BoxDecoration(
            color: ZaadTokens.card,
            borderRadius: BorderRadius.circular(ZaadTokens.radiusSm),
            border: Border.all(color: ZaadTokens.line),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(ZaadTokens.radiusSm),
            child: table,
          ),
        );
      },
    );
  }

  Widget _buildViewport({
    required double viewportWidth,
    required double viewportHeight,
    required bool canScrollSideways,
    bool shrinkWrap = false,
  }) {
    final width = math.max(_tableWidth, viewportWidth);
    final height = viewportHeight.isFinite ? viewportHeight : (_headerHeight + widget.rows.length * _rowHeight);

    return Listener(
      onPointerSignal: _onPointerSignal,
      child: Scrollbar(
        controller: _horizontal,
        thumbVisibility: canScrollSideways,
        notificationPredicate: (notification) => notification.metrics.axis == Axis.horizontal,
        child: SingleChildScrollView(
          controller: _horizontal,
          primary: false,
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: width,
            height: shrinkWrap ? height : viewportHeight,
            child: Column(
              children: [
                _HeaderRow(columns: widget.columns, widths: _columnWidths, tableWidth: width),
                Expanded(
                  child: Scrollbar(
                    controller: _vertical,
                    thumbVisibility: widget.rows.length > 12,
                    child: ListView.builder(
                      controller: _vertical,
                      primary: false,
                      itemExtent: _rowHeight,
                      itemCount: widget.rows.length,
                      itemBuilder: (context, index) {
                        final row = _DataRow(
                          values: widget.rows[index],
                          widths: _columnWidths,
                          tableWidth: width,
                          maxCellLength: widget.maxCellLength,
                          even: index.isEven,
                        );
                        if (widget.onRowTap == null) return row;
                        return InkWell(
                          onTap: () => widget.onRowTap!(index),
                          child: row,
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || !_horizontal.hasClients) return;
    final sideways = event.scrollDelta.dx != 0
        ? event.scrollDelta.dx
        : HardwareKeyboard.instance.isShiftPressed
            ? event.scrollDelta.dy
            : 0.0;
    if (sideways == 0) return;
    final next = (_horizontal.offset + sideways).clamp(0.0, _horizontal.position.maxScrollExtent);
    _horizontal.jumpTo(next);
  }
}

class _HeaderRow extends StatelessWidget {
  const _HeaderRow({
    required this.columns,
    required this.widths,
    required this.tableWidth,
  });

  final List<String> columns;
  final List<double> widths;
  final double tableWidth;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: tableWidth,
      height: _ZaadScrollableTableState._headerHeight,
      color: ZaadTokens.primary,
      child: Row(
        children: [
          for (var i = 0; i < columns.length; i++)
            SizedBox(
              width: widths[i],
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    columns[i],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _ZaadScrollableTableState._headerStyle,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DataRow extends StatelessWidget {
  const _DataRow({
    required this.values,
    required this.widths,
    required this.tableWidth,
    required this.maxCellLength,
    required this.even,
  });

  final List<String> values;
  final List<double> widths;
  final double tableWidth;
  final int maxCellLength;
  final bool even;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: even ? ZaadTokens.card : ZaadTokens.surface,
        border: const Border(bottom: BorderSide(color: ZaadTokens.line2)),
      ),
      child: SizedBox(
        width: tableWidth,
        height: _ZaadScrollableTableState._rowHeight,
        child: Row(
          children: [
            for (var i = 0; i < widths.length; i++)
              SizedBox(
                width: widths[i],
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: _ZaadTableCell(
                      value: i < values.length ? values[i] : '',
                      maxLength: maxCellLength,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class ZaadDataTable extends StatelessWidget {
  const ZaadDataTable({
    super.key,
    required this.columns,
    required this.rows,
    this.maxCellLength = 120,
  });

  final List<String> columns;
  final List<List<String>> rows;
  final int maxCellLength;

  @override
  Widget build(BuildContext context) {
    return ZaadScrollableTable(
      columns: columns,
      rows: rows,
      maxCellLength: maxCellLength,
      expand: false,
    );
  }
}

class _ZaadTableCell extends StatelessWidget {
  const _ZaadTableCell({required this.value, required this.maxLength});

  final String value;
  final int maxLength;

  @override
  Widget build(BuildContext context) {
    final truncated = value.length > maxLength;
    final text = truncated ? '${value.substring(0, maxLength)}…' : value;
    final child = Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: _ZaadScrollableTableState._cellStyle,
    );
    if (!truncated && value.length < 28) return child;
    return Tooltip(
      message: value,
      waitDuration: const Duration(milliseconds: 400),
      child: child,
    );
  }
}
