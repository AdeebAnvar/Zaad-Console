import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../app/console_session_cubit.dart';
import '../../shared/widgets/animated_landing.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/page_header.dart';
import '../../shared/widgets/responsive.dart';
import 'health_cubit.dart';

class HealthScreen extends StatelessWidget {
  const HealthScreen({super.key});

  @override
  Widget build(BuildContext context) {
    if (!context.watch<ConsoleSessionCubit>().state.hasDatabase) {
      return const EmptyState(message: 'Open a database first (Open panel).');
    }

    final cubit = context.read<HealthCubit>();
    final state = context.watch<HealthCubit>().state;

    if (state.loading && state.health == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final h = state.health;
    if (h == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (state.error != null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: SelectableText(
                  'Health summary failed:\n${state.error}',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            FilledButton(
              onPressed: cubit.refresh,
              child: const Text('Load health summary'),
            ),
          ],
        ),
      );
    }

    return ResponsivePage(
      child: ListView(
        padding: context.pagePadding,
        children: [
          AnimatedLanding(
            child: PageHeader(
              icon: Icons.favorite_outline_rounded,
              title: 'Health Summary',
              subtitle: 'Terminal role, counts, and database snapshot.',
              trailing: IconButton.filledTonal(
                onPressed: cubit.refresh,
                icon: const Icon(Icons.refresh_rounded),
                tooltip: 'Refresh',
              ),
            ),
          ),
          AnimatedLanding(
            delay: const Duration(milliseconds: 70),
            child: InfoCard(
              icon: Icons.storefront_outlined,
              title: 'Logged-in branch users',
              children: [
                for (final user in context.watch<ConsoleSessionCubit>().state.identity?.users ?? const [])
                  InfoRow(
                    label: user.name,
                    value: [user.usertype, if (user.role != null && user.role!.isNotEmpty) user.role].join(' · '),
                  ),
                if ((context.watch<ConsoleSessionCubit>().state.identity?.users ?? const []).isEmpty)
                  const InfoRow(label: 'Users', value: 'None found for this branch'),
              ],
            ),
          ),
          AnimatedLanding(
            delay: const Duration(milliseconds: 80),
            child: InfoCard(
              icon: Icons.point_of_sale_rounded,
              title: 'Terminal',
          children: [
            InfoRow(label: 'Role (MAIN/SUB)', value: h.terminalRole),
            InfoRow(label: 'Role source', value: h.roleSource),
            InfoRow(label: 'Branch ID', value: '${h.branchId ?? '—'}'),
            InfoRow(
              label: 'Branch name',
              value: context.watch<ConsoleSessionCubit>().state.identity?.branchName ?? '—',
            ),
            InfoRow(label: 'Session user role', value: h.sessionUserRole ?? '—'),
            InfoRow(
              label: 'Logged-in user',
              value: context.watch<ConsoleSessionCubit>().state.identity?.sessionUserName ?? '—',
            ),
            ],
          ),
          ),
          AnimatedLanding(
            delay: const Duration(milliseconds: 120),
            child: InfoCard(
              icon: Icons.numbers_rounded,
              title: 'Counts',
          children: [
            InfoRow(label: 'Total orders', value: '${h.orderCount}'),
            InfoRow(label: 'Active items', value: '${h.activeItemCount}'),
            if (h.catalogItemsNote != null)
              InfoRow(label: 'Catalog note', value: h.catalogItemsNote!),
            InfoRow(label: 'Categories', value: '${h.categoryCount}'),
            ],
          ),
          ),
          AnimatedLanding(
            delay: const Duration(milliseconds: 160),
            child: InfoCard(
              icon: Icons.storage_rounded,
              title: 'Database',
          children: [
            InfoRow(label: 'File size', value: formatBytes(h.dbFileSizeBytes)),
            InfoRow(label: 'Last order created_at', value: h.lastOrderCreatedAt ?? '—'),
            InfoRow(label: 'Last sync', value: h.lastSyncLabel ?? '—'),
            ],
          ),
          ),
        if (h.backupInfo != null)
          AnimatedLanding(
            delay: const Duration(milliseconds: 200),
            child: InfoCard(
              icon: Icons.backup_rounded,
              title: 'Backup folder',
            children: [
              InfoRow(label: 'Path', value: h.backupInfo!.path),
              InfoRow(label: '.db.gz snapshots', value: '${h.backupInfo!.gzCount}'),
              InfoRow(label: '.meta.json sidecars', value: '${h.backupInfo!.sidecarCount}'),
              InfoRow(
                label: 'Newest backup',
                value: h.backupInfo!.newestBackupDate?.toLocal().toString() ?? '—',
              ),
            ],
          ),
          ),
        ],
      ),
    );
  }
}
