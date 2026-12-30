import 'package:flutter/material.dart';

import 'responsive.dart';

class PaginationBar extends StatelessWidget {
  const PaginationBar({
    super.key,
    required this.offset,
    required this.limit,
    required this.totalItems,
    required this.onOffsetChanged,
    this.loading = false,
    this.pageSizeOptions = const [50, 100, 200],
    this.onPageSizeChanged,
  });

  final int offset;
  final int limit;
  final int totalItems;
  final bool loading;
  final ValueChanged<int> onOffsetChanged;
  final List<int> pageSizeOptions;
  final ValueChanged<int>? onPageSizeChanged;

  int get _currentPage => totalItems == 0 ? 1 : (offset ~/ limit) + 1;

  int get _totalPages => totalItems == 0 ? 1 : ((totalItems - 1) ~/ limit) + 1;

  int get _start => totalItems == 0 ? 0 : offset + 1;

  int get _end {
    if (totalItems == 0) return 0;
    final end = offset + limit;
    return end > totalItems ? totalItems : end;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = context.isCompact || constraints.maxWidth < 620;
        return _buildBar(context, compact);
      },
    );
  }

  Widget _buildBar(BuildContext context, bool compact) {

    final nav = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          onPressed: !loading && offset > 0 ? () => onOffsetChanged(0) : null,
          icon: const Icon(Icons.first_page),
          tooltip: 'First page',
          visualDensity: VisualDensity.compact,
        ),
        IconButton(
          onPressed: !loading && offset > 0 ? () => onOffsetChanged(offset - limit) : null,
          icon: const Icon(Icons.chevron_left),
          tooltip: 'Previous page',
          visualDensity: VisualDensity.compact,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text(
            'Page $_currentPage of $_totalPages',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        IconButton(
          onPressed: !loading && _end < totalItems ? () => onOffsetChanged(offset + limit) : null,
          icon: const Icon(Icons.chevron_right),
          tooltip: 'Next page',
          visualDensity: VisualDensity.compact,
        ),
        IconButton(
          onPressed: !loading && _end < totalItems ? () => onOffsetChanged((_totalPages - 1) * limit) : null,
          icon: const Icon(Icons.last_page),
          tooltip: 'Last page',
          visualDensity: VisualDensity.compact,
        ),
      ],
    );

    final pageSize = onPageSizeChanged == null
        ? null
        : DropdownButton<int>(
            value: pageSizeOptions.contains(limit) ? limit : pageSizeOptions.first,
            isDense: true,
            underline: const SizedBox.shrink(),
            items: pageSizeOptions
                .map((n) => DropdownMenuItem(value: n, child: Text('$n / page')))
                .toList(),
            onChanged: loading ? null : (v) => onPageSizeChanged!(v!),
          );

    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            totalItems == 0 ? '0 rows' : 'Rows $_start–$_end of $totalItems',
            style: Theme.of(context).textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Center(child: nav),
          if (pageSize != null) ...[
            const SizedBox(height: 4),
            Center(child: pageSize),
          ],
        ],
      );
    }

    return Row(
      children: [
        Text(
          totalItems == 0 ? '0 rows' : 'Rows $_start–$_end of $totalItems',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const Spacer(),
        if (pageSize != null) ...[
          pageSize,
          const SizedBox(width: 16),
        ],
        nav,
      ],
    );
  }
}
