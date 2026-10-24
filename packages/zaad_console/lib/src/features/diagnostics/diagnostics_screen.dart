import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../app/console_session_cubit.dart';
import '../../core/db/diagnostic_queries.dart';
import '../../core/theme/zaad_tokens.dart';
import '../../shared/widgets/animated_landing.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/page_header.dart';
import '../../shared/widgets/responsive.dart';
import 'diagnostics_cubit.dart';

class DiagnosticsScreen extends StatelessWidget {
  const DiagnosticsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    if (!context.watch<ConsoleSessionCubit>().state.hasDatabase) {
      return const EmptyState(message: 'Open a database first (Open panel).');
    }

    final cubit = context.read<DiagnosticsCubit>();
    final state = context.watch<DiagnosticsCubit>().state;

    if (state.loading && state.checks.isEmpty) {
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
                onPressed: cubit.refresh,
                icon: const Icon(Icons.refresh_rounded),
                tooltip: 'Re-run checks',
              ),
            ),
          ),
          if (state.error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SelectableText(
                'Diagnostics failed:\n${state.error}',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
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
            color: ok ? ZaadTokens.emerald : scheme.error,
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
