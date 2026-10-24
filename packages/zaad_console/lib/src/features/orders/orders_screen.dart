import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../app/console_session_cubit.dart';
import '../../core/db/zaad_tables.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/responsive.dart';
import 'orders_cubit.dart';

class OrdersScreen extends StatelessWidget {
  const OrdersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    if (!context.watch<ConsoleSessionCubit>().state.hasDatabase) {
      return const EmptyState(message: 'Open a database first (Open panel).');
    }
    return const _OrdersView();
  }
}

class _OrdersView extends StatefulWidget {
  const _OrdersView();

  @override
  State<_OrdersView> createState() => _OrdersViewState();
}

class _OrdersViewState extends State<_OrdersView> {
  late final OrdersCubit _cubit = context.read<OrdersCubit>();
  late final _controller = TextEditingController(text: _cubit.state.query);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _search() => _cubit.search(_controller.text, clearSelection: context.isCompact);

  Widget _buildListPanel(BuildContext context, OrdersState state) {
    final results = state.results;
    final selected = state.selected;
    return Column(
      children: [
        Padding(
          padding: context.pagePadding.copyWith(bottom: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _controller,
                decoration: const InputDecoration(
                  labelText: 'Invoice number or order ID',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                onSubmitted: (_) => _search(),
              ),
              const SizedBox(height: 8),
              ResponsiveToolbar(
                children: [
                  FilledButton(
                    onPressed: state.searching ? null : _search,
                    child: state.searching
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Search'),
                  ),
                  OutlinedButton(
                    onPressed: state.searching
                        ? null
                        : () {
                            _controller.clear();
                            _search();
                          },
                    child: const Text('Show all'),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (state.totalOrderCount case final total? when results.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                total > results.length
                    ? 'Showing ${results.length} of $total orders (newest first)'
                    : '$total orders (newest first)',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
        if (state.error != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(state.error!, style: TextStyle(color: Colors.red.shade700)),
          ),
        Expanded(
          child: results.isEmpty
              ? EmptyState(
                  message: state.searching
                      ? 'Loading orders…'
                      : 'No orders found. Search by invoice number or numeric order id.',
                )
              : ListView.builder(
                  itemCount: results.length,
                  itemBuilder: (context, i) {
                    final row = results[i];
                    final id = row[OrdersCols.id];
                    final invoice = row[OrdersCols.invoiceNumber];
                    final status = row[OrdersCols.status];
                    final createdAt = row[OrdersCols.createdAt];
                    return ListTile(
                      selected: selected?[OrdersCols.id] == id,
                      title: Text('$invoice'),
                      subtitle: Text('id=$id · $status · $createdAt'),
                      trailing: context.isCompact ? const Icon(Icons.chevron_right) : null,
                      onTap: () => _cubit.select((id as num).toInt()),
                    );
                  },
                ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<OrdersCubit>().state;
    final selected = state.selected;

    final detail = selected == null
        ? const EmptyState(message: 'Select an order to view details.')
        : _OrderDetailPanel(order: selected);

    return ResponsiveSplitView(
      resizable: true,
      initialListWidth: 360,
      showDetail: selected != null,
      onBack: _cubit.clearSelection,
      backLabel: 'Back to orders',
      list: _buildListPanel(context, state),
      detail: detail,
    );
  }
}

class _OrderDetailPanel extends StatelessWidget {
  const _OrderDetailPanel({required this.order});

  final Map<String, Object?> order;

  @override
  Widget build(BuildContext context) {
    final payments = <String, Object?>{
      'cash': order[OrdersCols.cashAmount],
      'credit': order[OrdersCols.creditAmount],
      'card': order[OrdersCols.cardAmount],
      'online': order[OrdersCols.onlineAmount],
    };

    return ListView(
      padding: context.pagePadding,
      children: [
        Text('Order #${order[OrdersCols.id]}', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        InfoRow(label: 'Invoice', value: '${order[OrdersCols.invoiceNumber]}'),
        InfoRow(label: 'Status', value: '${order[OrdersCols.status]}'),
        InfoRow(label: 'Type', value: '${order[OrdersCols.orderType] ?? '—'}'),
        InfoRow(label: 'Created', value: '${order[OrdersCols.createdAt]}'),
        InfoRow(label: 'Branch', value: '${order[OrdersCols.branchId]}'),
        InfoRow(label: 'server_order_id', value: '${order[OrdersCols.serverOrderId] ?? '—'}'),
        InfoRow(label: 'sale_push_uuid', value: '${order[OrdersCols.salePushUuid] ?? '—'}'),
        InfoRow(label: 'pickup_token', value: '${order[OrdersCols.pickupToken] ?? '—'}'),
        InfoRow(label: 'hub_sync_pending', value: '${order[OrdersCols.hubSyncPending]}'),
        const Divider(height: 24),
        Text('Amounts', style: Theme.of(context).textTheme.titleMedium),
        InfoRow(label: 'Total', value: '${order[OrdersCols.totalAmount]}'),
        InfoRow(label: 'Discount', value: '${order[OrdersCols.discountAmount] ?? 0}'),
        InfoRow(label: 'Final', value: '${order[OrdersCols.finalAmount]}'),
        const Divider(height: 24),
        Text('Payments', style: Theme.of(context).textTheme.titleMedium),
        ...payments.entries.map((e) => InfoRow(label: e.key, value: '${e.value ?? 0}')),
        if (order['_hub_metadata_parsed'] != null) ...[
          const Divider(height: 24),
          Text('hub_metadata', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            color: Colors.grey.shade100,
            child: SelectableText(
              const JsonEncoder.withIndent('  ').convert(order['_hub_metadata_parsed']),
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ),
        ],
        if (order['_order_logs'] != null) ...[
          const Divider(height: 24),
          Text('order_logs matches', style: Theme.of(context).textTheme.titleMedium),
          ...((order['_order_logs'] as List).cast<Map<String, Object?>>()).map(
            (log) => ListTile(
              dense: true,
              title: Text('log #${log['id']} · synced=${log['synced']}'),
              subtitle: Text('${log['created_at']}'),
            ),
          ),
        ],
      ],
    );
  }
}
