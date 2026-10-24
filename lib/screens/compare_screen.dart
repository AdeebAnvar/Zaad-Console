import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../services/picked_file_resolver.dart';
import '../state/doctor_state.dart';
import '../widgets/animated_landing.dart';
import '../widgets/common.dart';
import '../widgets/page_header.dart';
import '../widgets/responsive.dart';
import 'compare/compare_tables_panel.dart';

class CompareScreen extends StatelessWidget {
  const CompareScreen({super.key});

  Future<void> _pickFile(BuildContext context, {required bool sideA}) async {
    final path = await PickedFileResolver.pickDatabaseFilePath(
      dialogTitle: sideA ? 'Select first pos.sqlite' : 'Select second pos.sqlite',
    );
    if (path == null || !context.mounted) return;
    final state = context.read<DoctorState>();
    if (sideA) {
      await state.openCompareSideA(path);
    } else {
      await state.openCompareSideB(path);
    }
  }

  Future<void> _pickFolder(BuildContext context, {required bool sideA}) async {
    final path = await PickedFileResolver.pickFolderPath(
      dialogTitle: sideA ? 'Select first ZaadPOS folder' : 'Select second ZaadPOS folder',
    );
    if (path == null || !context.mounted) return;
    final state = context.read<DoctorState>();
    if (sideA) {
      await state.openCompareSideA(path);
    } else {
      await state.openCompareSideB(path);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<DoctorState>();
    final compact = context.isCompact;

    return ResponsivePage(
      maxWidth: 1400,
      child: ListView(
        padding: context.pagePadding,
        children: [
          AnimatedLanding(
            child: PageHeader(
              icon: Icons.compare_arrows_rounded,
              title: 'Compare Databases',
              subtitle: 'Pick two different pos.sqlite files. Each table is compared side-by-side '
                  'with matching rows highlighted in green.',
            ),
          ),
          AnimatedLanding(
            delay: const Duration(milliseconds: 80),
            child: compact
                ? Column(
                    children: [
                      _DatabaseSideCard(
                        label: 'Database A',
                        path: state.compareDbAPath,
                        usesPrimary: state.primaryDb != null &&
                            state.compareDbAPath == state.primaryDb!.filePath,
                        onPickFile: () => _pickFile(context, sideA: true),
                        onPickFolder: () => _pickFolder(context, sideA: true),
                        onClear: state.compareDbAPath != null ? state.clearCompareSideA : null,
                      ),
                      const SizedBox(height: 12),
                      _DatabaseSideCard(
                        label: 'Database B',
                        path: state.compareDbBPath,
                        onPickFile: () => _pickFile(context, sideA: false),
                        onPickFolder: () => _pickFolder(context, sideA: false),
                        onClear: state.compareDbBPath != null ? state.clearCompareSideB : null,
                      ),
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _DatabaseSideCard(
                          label: 'Database A',
                          path: state.compareDbAPath,
                          usesPrimary: state.primaryDb != null &&
                              state.compareDbAPath == state.primaryDb!.filePath,
                          onPickFile: () => _pickFile(context, sideA: true),
                          onPickFolder: () => _pickFolder(context, sideA: true),
                          onClear: state.compareDbAPath != null ? state.clearCompareSideA : null,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 48),
                        child: Column(
                          children: [
                            Icon(Icons.compare_arrows_rounded, color: Theme.of(context).colorScheme.primary),
                            const SizedBox(height: 8),
                            if (state.compareDbA != null &&
                                state.compareDbB != null &&
                                state.compareDbA != state.primaryDb)
                              IconButton.filledTonal(
                                onPressed: state.swapCompareSides,
                                icon: const Icon(Icons.swap_horiz_rounded),
                                tooltip: 'Swap A ↔ B',
                              ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: _DatabaseSideCard(
                          label: 'Database B',
                          path: state.compareDbBPath,
                          onPickFile: () => _pickFile(context, sideA: false),
                          onPickFolder: () => _pickFolder(context, sideA: false),
                          onClear: state.compareDbBPath != null ? state.clearCompareSideB : null,
                        ),
                      ),
                    ],
                  ),
          ),
          if (!state.canCompare)
            AnimatedLanding(
              delay: const Duration(milliseconds: 120),
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  state.primaryDb != null && state.compareDbAPath == null
                      ? 'Database A will use the file opened in Open — or pick a different file for A.'
                      : 'Select both Database A and Database B to run the comparison.',
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13),
                ),
              ),
            ),
          if (state.canCompare)
            AnimatedLanding(
              delay: const Duration(milliseconds: 120),
              child: Padding(
                padding: const EdgeInsets.only(top: 16),
                child: FilledButton.icon(
                  onPressed: state.loadingCompare ? null : state.runCompare,
                  icon: state.loadingCompare
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.play_arrow_rounded),
                  label: Text(state.compareResult == null ? 'Run compare' : 'Re-run compare'),
                ),
              ),
            ),
          if (state.compareError != null)
            AnimatedLanding(
              child: Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Material(
                  color: Theme.of(context).colorScheme.errorContainer.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(14),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: SelectableText(
                      state.compareError!,
                      style: TextStyle(color: Theme.of(context).colorScheme.onErrorContainer),
                    ),
                  ),
                ),
              ),
            ),
          if (state.loadingCompare && state.compareResult == null)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (state.compareResult != null && state.compareDbA != null && state.compareDbB != null)
            AnimatedLanding(
              delay: const Duration(milliseconds: 160),
              child: CompareTablesPanel(
                result: state.compareResult!,
                dbA: state.compareDbA!,
                dbB: state.compareDbB!,
              ),
            ),
        ],
      ),
    );
  }
}

class _DatabaseSideCard extends StatelessWidget {
  const _DatabaseSideCard({
    required this.label,
    required this.path,
    required this.onPickFile,
    required this.onPickFolder,
    this.onClear,
    this.usesPrimary = false,
  });

  final String label;
  final String? path;
  final bool usesPrimary;
  final VoidCallback onPickFile;
  final VoidCallback onPickFolder;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasFile = path != null;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.storage_rounded, size: 20, color: scheme.primary),
                const SizedBox(width: 8),
                Text(label, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                const Spacer(),
                if (onClear != null)
                  IconButton(
                    onPressed: onClear,
                    icon: const Icon(Icons.close_rounded, size: 20),
                    tooltip: 'Clear',
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (hasFile) ...[
              if (usesPrimary)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: StatusBadge(ok: true, label: 'From Open panel'),
                ),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: SelectableText(
                  path!,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12, height: 1.4),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                p.basename(path!),
                style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
              ),
            ] else
              Text(
                'No file selected',
                style: TextStyle(color: scheme.onSurfaceVariant, fontStyle: FontStyle.italic),
              ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: onPickFile,
                  icon: const Icon(Icons.insert_drive_file_outlined, size: 18),
                  label: const Text('pos.sqlite'),
                ),
                OutlinedButton.icon(
                  onPressed: onPickFolder,
                  icon: const Icon(Icons.folder_open_rounded, size: 18),
                  label: const Text('ZaadPOS folder'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
