import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../db/zaad_tables.dart';
import '../state/doctor_state.dart';
import '../widgets/common.dart';
import '../widgets/responsive.dart';

class OrderSearchScreen extends StatefulWidget {
  const OrderSearchScreen({super.key});

  @override
  State<OrderSearchScreen> createState() => _OrderSearchScreenState();
}

class _OrderSearchScreenState extends State<OrderSearchScreen> {
  final _controller = TextEditingController();
  List<Map<String, Object?>> _results = [];
  Map<String, Object?>? _selected;
  bool _searching = false;
  String? _error;
  int? _totalOrderCount;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _search());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final state = context.read<DoctorState>();
    final db = state.primaryDb;
    if (db == null) return;

    setState(() {
      _searching = true;
      _error = null;
      if (context.isCompact) _selected = null;
    });

    try {
      final rows = await db.searchOrders(_controller.text);
      final total = _controller.text.trim().isEmpty
          ? db.scalarInt('SELECT COUNT(*) FROM ${ZaadTables.orders}')
          : null;
      setState(() {
        _results = rows;
        _totalOrderCount = total;
      });
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _searching = false);
    }
  }

  Future<void> _selectOrder(int id) async {
    final db = context.read<DoctorState>().primaryDb;
    if (db == null) return;
    final detail = await db.orderDetail(id);
    setState(() => _selected = detail);
  }

  Widget _buildListPanel(BuildContext context) {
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
                    onPressed: _searching ? null : _search,
                    child: _searching
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Search'),
                  ),
                  OutlinedButton(
                    onPressed: _searching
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
        if (_totalOrderCount != null && _results.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                _totalOrderCount! > _results.length
                    ? 'Showing ${_results.length} of $_totalOrderCount orders (newest first)'
                    : '$_totalOrderCount orders (newest first)',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(_error!, style: TextStyle(color: Colors.red.shade700)),
          ),
        Expanded(
          child: _results.isEmpty
              ? EmptyState(
                  message: _searching
                      ? 'Loading orders…'
                      : 'No orders found. Search by invoice number or numeric order id.',
                )
              : ListView.builder(
                  itemCount: _results.length,
                  itemBuilder: (context, i) {
                    final row = _results[i];
                    final id = row[OrdersCols.id];
                    final invoice = row[OrdersCols.invoiceNumber];
                    final status = row[OrdersCols.status];
                    final createdAt = row[OrdersCols.createdAt];
                    return ListTile(
                      selected: _selected?[OrdersCols.id] == id,
                      title: Text('$invoice'),
                      subtitle: Text('id=$id · $status · $createdAt'),
                      trailing: context.isCompact ? const Icon(Icons.chevron_right) : null,
                      onTap: () => _selectOrder((id as num).toInt()),
                    );
                  },
                ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<DoctorState>();
    if (!state.hasDatabase) {
      return const EmptyState(message: 'Open a database first (Open panel).');
    }

    final detail = _selected == null
        ? const EmptyState(message: 'Select an order to view details.')
        : _OrderDetailPanel(order: _selected!);

    return ResponsiveSplitView(
      resizable: true,
      initialListWidth: 360,
      showDetail: _selected != null,
      onBack: () => setState(() => _selected = null),
      backLabel: 'Back to orders',
      list: _buildListPanel(context),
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
