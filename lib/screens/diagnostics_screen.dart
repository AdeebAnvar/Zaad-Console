import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../db/diagnostic_queries.dart';
import '../state/doctor_state.dart';
import '../widgets/animated_landing.dart';
import '../widgets/common.dart';
import '../widgets/page_header.dart';
import '../widgets/responsive.dart';

class DiagnosticsScreen extends StatelessWidget {
  const DiagnosticsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<DoctorState>();
    if (!state.hasDatabase) {
      return const EmptyState(message: 'Open a database first (Open panel).');
    }

    if (state.loadingDiagnostics && state.checks.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    return ResponsivePage(
      child: ListView(
        padding: context.pagePadding,
        children: [
          AnimatedLanding(
            child: PageHeader(
              icon: Icons.rule_folder_rounded,
              title: 'Diagnostic Checks',
              subtitle: 'Read-only audits — nothing is modified.',
              trailing: IconButton.filledTonal(
                onPressed: state.refreshDiagnostics,
                icon: const Icon(Icons.refresh_rounded),
                tooltip: 'Re-run checks',
              ),
            ),
          ),
          ...state.checks.asMap().entries.map(
                (e) => AnimatedLanding(
                  delay: Duration(milliseconds: 60 * e.key),
                  child: _CheckTile(check: e.value),
                ),
              ),
        ],
      ),
    );
  }
}

class _CheckTile extends StatelessWidget {
  const _CheckTile({required this.check});

  final DiagnosticCheck check;

  @override
  Widget build(BuildContext context) {
    final ok = check.isOk;
    final scheme = Theme.of(context).colorScheme;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          leading: Icon(
            ok ? Icons.check_circle_rounded : Icons.error_rounded,
            color: ok ? const Color(0xFF059669) : scheme.error,
          ),
          title: Text(check.title, style: const TextStyle(fontWeight: FontWeight.w500)),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              children: [
                StatusBadge(ok: ok, label: ok ? 'OK' : 'ISSUE'),
                const SizedBox(width: 8),
                Text('${check.count} found', style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13)),
              ],
            ),
          ),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: DetailTable(rows: check.details),
            ),
          ],
        ),
      ),
    );
  }
}
