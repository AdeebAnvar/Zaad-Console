import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/doctor_state.dart';
import '../widgets/animated_landing.dart';
import '../widgets/common.dart';
import '../widgets/page_header.dart';
import '../widgets/responsive.dart';

class HealthScreen extends StatelessWidget {
  const HealthScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<DoctorState>();
    if (!state.hasDatabase) {
      return const EmptyState(message: 'Open a database first (Open panel).');
    }

    if (state.loadingHealth && state.health == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final h = state.health;
    if (h == null) {
      return Center(
        child: FilledButton(
          onPressed: state.refreshHealth,
          child: const Text('Load health summary'),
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
                onPressed: state.refreshHealth,
                icon: const Icon(Icons.refresh_rounded),
                tooltip: 'Refresh',
              ),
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
            InfoRow(label: 'Session user role', value: h.sessionUserRole ?? '—'),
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
