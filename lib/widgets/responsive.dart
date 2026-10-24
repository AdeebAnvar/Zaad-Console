import 'package:flutter/material.dart';

abstract final class AppBreakpoints {
  static const compact = 720;
  static const medium = 1100;
}

extension ResponsiveContext on BuildContext {
  double get screenWidth => MediaQuery.sizeOf(this).width;

  bool get isCompact => screenWidth < AppBreakpoints.compact;

  bool get isMedium =>
      screenWidth >= AppBreakpoints.compact && screenWidth < AppBreakpoints.medium;

  bool get isExpanded => screenWidth >= AppBreakpoints.medium;

  EdgeInsets get pagePadding => EdgeInsets.all(isCompact ? 16 : 24);
}

/// Side-by-side on wide screens; list OR detail on compact with a back affordance.
class ResponsiveSplitView extends StatelessWidget {
  const ResponsiveSplitView({
    super.key,
    required this.list,
    required this.detail,
    required this.showDetail,
    this.onBack,
    this.listFlex = 2,
    this.detailFlex = 3,
    this.backLabel = 'Back to list',
    this.resizable = false,
    this.initialListWidth = 240,
    this.minListWidth = 160,
    this.minDetailWidth = 280,
  });

  final Widget list;
  final Widget detail;
  final bool showDetail;
  final VoidCallback? onBack;
  final int listFlex;
  final int detailFlex;
  final String backLabel;
  final bool resizable;
  final double initialListWidth;
  final double minListWidth;
  final double minDetailWidth;

  @override
  Widget build(BuildContext context) {
    if (context.isCompact) {
      if (showDetail) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: onBack,
                icon: const Icon(Icons.arrow_back, size: 18),
                label: Text(backLabel),
              ),
            ),
            const Divider(height: 1),
            Expanded(child: detail),
          ],
        );
      }
      return list;
    }

    if (resizable) {
      return _ResizableSplitPane(
        list: list,
        detail: detail,
        initialListWidth: initialListWidth,
        minListWidth: minListWidth,
        minDetailWidth: minDetailWidth,
      );
    }

    return Row(
      children: [
        Expanded(flex: listFlex, child: list),
        const VerticalDivider(width: 1),
        Expanded(flex: detailFlex, child: detail),
      ],
    );
  }
}

class _ResizableSplitPane extends StatefulWidget {
  const _ResizableSplitPane({
    required this.list,
    required this.detail,
    required this.initialListWidth,
    required this.minListWidth,
    required this.minDetailWidth,
  });

  final Widget list;
  final Widget detail;
  final double initialListWidth;
  final double minListWidth;
  final double minDetailWidth;

  @override
  State<_ResizableSplitPane> createState() => _ResizableSplitPaneState();
}

class _ResizableSplitPaneState extends State<_ResizableSplitPane> {
  static const _handleWidth = 6.0;

  late double _listWidth;

  @override
  void initState() {
    super.initState();
    _listWidth = widget.initialListWidth;
  }

  void _onDrag(double delta, double maxWidth) {
    setState(() {
      final maxList = maxWidth - widget.minDetailWidth - _handleWidth;
      _listWidth = (_listWidth + delta).clamp(widget.minListWidth, maxList);
    });
  }

  @override
  Widget build(BuildContext context) {
    final dividerColor = Theme.of(context).dividerColor;

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        final maxList = maxWidth - widget.minDetailWidth - _handleWidth;
        final listWidth = _listWidth.clamp(widget.minListWidth, maxList).toDouble();

        return Row(
          children: [
            SizedBox(width: listWidth, child: widget.list),
            MouseRegion(
              cursor: SystemMouseCursors.resizeColumn,
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onHorizontalDragUpdate: (d) => _onDrag(d.delta.dx, maxWidth),
                child: SizedBox(
                  width: _handleWidth,
                  child: Center(
                    child: Container(
                      width: 1,
                      color: dividerColor,
                    ),
                  ),
                ),
              ),
            ),
            Expanded(child: widget.detail),
          ],
        );
      },
    );
  }
}

/// Stacks toolbar actions on narrow screens.
class ResponsiveToolbar extends StatelessWidget {
  const ResponsiveToolbar({
    super.key,
    required this.children,
    this.spacing = 8,
    this.runSpacing = 8,
  });

  final List<Widget> children;
  final double spacing;
  final double runSpacing;

  @override
  Widget build(BuildContext context) {
    if (context.isCompact) {
      return Wrap(
        spacing: spacing,
        runSpacing: runSpacing,
        children: children,
      );
    }

    return Row(
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) SizedBox(width: spacing),
          children[i],
        ],
      ],
    );
  }
}

/// Constrains scrollable page content on very wide monitors.
class ResponsivePage extends StatelessWidget {
  const ResponsivePage({
    super.key,
    required this.child,
    this.maxWidth = 1200,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}
