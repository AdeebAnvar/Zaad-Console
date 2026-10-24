import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../app/console_config.dart';
import '../../app/console_session_cubit.dart';
import '../../core/db/pos_db_locator.dart';
import '../../core/platform_support.dart';
import '../../shared/widgets/animated_landing.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/detected_databases.dart';
import '../../shared/widgets/page_header.dart';
import '../../shared/widgets/responsive.dart';

class OpenScreen extends StatefulWidget {
  const OpenScreen({super.key});

  @override
  State<OpenScreen> createState() => _OpenScreenState();
}

class _OpenScreenState extends State<OpenScreen> {
  late List<DetectedPosDb> _detected =
      context.read<ConsoleConfig>().canPickFiles ? PosDbLocator.findAll() : const [];

  Future<void> _pick(BuildContext context, Future<String?> Function(ConsoleFilePicker) pick) async {
    final picker = context.read<ConsoleConfig>().filePicker;
    if (picker == null) return;
    final path = await pick(picker);
    if (path != null && context.mounted) {
      await context.read<ConsoleSessionCubit>().open(path);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<ConsoleSessionCubit>().state;
    final config = context.read<ConsoleConfig>();
    final scheme = Theme.of(context).colorScheme;
    final db = state.db;

    return ResponsivePage(
      child: ListView(
        padding: context.pagePadding,
        children: [
          AnimatedLanding(
            child: PageHeader(
              icon: Icons.folder_open_rounded,
              title: 'Database',
              subtitle: config.canPickFiles
                  ? 'Read-only diagnostic viewer for ZaadPOS pos.sqlite. '
                      'Pick a database file or the shop ZaadPOS folder.'
                  : 'Read-only view of this terminal\'s pos.sqlite.',
            ),
          ),
          if (config.canPickFiles && PlatformSupport.isMobile)
            AnimatedLanding(
              delay: const Duration(milliseconds: 80),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: Text(
                  'On mobile: copy pos.sqlite (or the ZaadPOS folder) to Downloads or Files, '
                  'then pick it here. Close ZaadPOS on the terminal before opening.',
                  style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13, height: 1.45),
                ),
              ),
            ),
          if (config.canPickFiles)
            AnimatedLanding(
              delay: const Duration(milliseconds: 100),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: DetectedDatabasesList(
                  databases: _detected,
                  openPath: db?.filePath,
                  onOpen: (path) => context.read<ConsoleSessionCubit>().open(path),
                  onRescan: () => setState(() => _detected = PosDbLocator.findAll()),
                ),
              ),
            ),
          if (config.canPickFiles)
            AnimatedLanding(
              delay: const Duration(milliseconds: 120),
              child: Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  FilledButton.icon(
                    onPressed: state.opening ? null : () => _pick(context, (p) => p.pickDatabase()),
                    icon: const Icon(Icons.storage_rounded),
                    label: const Text('Open pos.sqlite'),
                  ),
                  OutlinedButton.icon(
                    onPressed: state.opening ? null : () => _pick(context, (p) => p.pickFolder()),
                    icon: const Icon(Icons.folder_open_rounded),
                    label: const Text('Open ZaadPOS folder'),
                  ),
                  if (state.hasDatabase)
                    TextButton.icon(
                      onPressed: context.read<ConsoleSessionCubit>().closeDatabase,
                      icon: const Icon(Icons.close_rounded),
                      label: const Text('Close database'),
                    ),
                ],
              ),
            ),
          if (state.opening)
            const Padding(
              padding: EdgeInsets.only(top: 20),
              child: LinearProgressIndicator(),
            ),
          if (state.error != null)
            AnimatedLanding(
              delay: const Duration(milliseconds: 160),
              child: Padding(
                padding: const EdgeInsets.only(top: 20),
                child: Material(
                  color: scheme.errorContainer.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(14),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: SelectableText(
                      state.error!,
                      style: TextStyle(color: scheme.onErrorContainer, height: 1.45),
                    ),
                  ),
                ),
              ),
            ),
          if (db != null)
            AnimatedLanding(
              delay: const Duration(milliseconds: 200),
              child: Padding(
                padding: const EdgeInsets.only(top: 24),
                child: InfoCard(
                  icon: Icons.link_rounded,
                  title: 'Resolved paths',
                  children: [
                    InfoRow(label: 'Database', value: db.filePath),
                    if (state.paths?.root != null)
                      InfoRow(label: 'ZaadPOS root', value: state.paths!.root),
                    if (state.paths?.backupPath != null)
                      InfoRow(label: 'Backup folder', value: state.paths!.backupPath!),
                    if (state.paths?.mediaPath != null)
                      InfoRow(label: 'Media folder', value: state.paths!.mediaPath!),
                    InfoRow(
                      label: 'WAL sidecar',
                      value: db.hasWalSidecar ? 'present (read-only snapshot)' : 'none',
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
