import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/picked_file_resolver.dart';
import '../state/doctor_state.dart';
import '../utils/platform_support.dart';
import '../widgets/animated_landing.dart';
import '../widgets/common.dart';
import '../widgets/page_header.dart';
import '../widgets/responsive.dart';

class OpenScreen extends StatelessWidget {
  const OpenScreen({super.key});

  Future<void> _pickFile(BuildContext context) async {
    final path = await PickedFileResolver.pickDatabaseFilePath();
    if (path != null && context.mounted) {
      await context.read<DoctorState>().openPath(path);
    }
  }

  Future<void> _pickFolder(BuildContext context) async {
    final path = await PickedFileResolver.pickFolderPath();
    if (path != null && context.mounted) {
      await context.read<DoctorState>().openPath(path);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<DoctorState>();
    final scheme = Theme.of(context).colorScheme;

    return ResponsivePage(
      child: ListView(
        padding: context.pagePadding,
        children: [
          AnimatedLanding(
            child: PageHeader(
              icon: Icons.folder_open_rounded,
              title: 'Open Database',
              subtitle: 'Read-only diagnostic viewer for ZaadPOS pos.sqlite. '
                  'Pick a database file or the shop ZaadPOS folder.',
            ),
          ),
          if (PlatformSupport.isMobile)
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
          AnimatedLanding(
            delay: const Duration(milliseconds: 120),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                FilledButton.icon(
                  onPressed: () => _pickFile(context),
                  icon: const Icon(Icons.storage_rounded),
                  label: const Text('Open pos.sqlite'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _pickFolder(context),
                  icon: const Icon(Icons.folder_open_rounded),
                  label: const Text('Open ZaadPOS folder'),
                ),
                if (state.hasDatabase)
                  TextButton.icon(
                    onPressed: state.closeAll,
                    icon: const Icon(Icons.close_rounded),
                    label: const Text('Close database'),
                  ),
              ],
            ),
          ),
          if (state.openError != null)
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
                      state.openError!,
                      style: TextStyle(color: scheme.onErrorContainer, height: 1.45),
                    ),
                  ),
                ),
              ),
            ),
          if (state.hasDatabase)
            AnimatedLanding(
              delay: const Duration(milliseconds: 200),
              child: Padding(
                padding: const EdgeInsets.only(top: 24),
                child: InfoCard(
                  icon: Icons.link_rounded,
                  title: 'Resolved paths',
                  children: [
                    InfoRow(label: 'Database', value: state.primaryDb!.filePath),
                    if (state.resolvedFolderRoot != null)
                      InfoRow(label: 'ZaadPOS root', value: state.resolvedFolderRoot!),
                    if (state.folderPaths?.backupPath != null)
                      InfoRow(label: 'Backup folder', value: state.folderPaths!.backupPath!),
                    if (state.folderPaths?.mediaPath != null)
                      InfoRow(label: 'Media folder', value: state.folderPaths!.mediaPath!),
                    InfoRow(
                      label: 'WAL sidecar',
                      value: state.primaryDb!.hasWalSidecar ? 'present (read-only snapshot)' : 'none',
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
