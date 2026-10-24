import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:path/path.dart' as p;

import '../../app/console_config.dart';
import '../../shared/widgets/animated_landing.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/page_header.dart';
import '../../shared/widgets/responsive.dart';
import 'compare_cubit.dart';
import 'compare_tables_panel.dart';

class CompareScreen extends StatelessWidget {
  const CompareScreen({super.key});

  Future<void> _pick(
    BuildContext context, {
    required bool sideA,
    required bool folder,
  }) async {
    final picker = context.read<ConsoleConfig>().filePicker;
    if (picker == null) return;
    final which = sideA ? 'first' : 'second';
    final path = folder
        ? await picker.pickFolder(dialogTitle: 'Select $which ZaadPOS folder')
        : await picker.pickDatabase(dialogTitle: 'Select $which pos.sqlite');
    if (path == null || !context.mounted) return;
    final cubit = context.read<CompareCubit>();
    await (sideA ? cubit.openSideA(path) : cubit.openSideB(path));
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<CompareCubit>();
    final state = context.watch<CompareCubit>().state;
    final canPick = context.read<ConsoleConfig>().canPickFiles;
    final compact = context.isCompact;

    final sideA = _DatabaseSideCard(
      label: 'Database A',
      path: state.dbA?.filePath,
      usesPrimary: state.aUsesPrimary,
      onPickFile: canPick ? () => _pick(context, sideA: true, folder: false) : null,
      onPickFolder: canPick ? () => _pick(context, sideA: true, folder: true) : null,
      onClear: state.dbA != null && canPick ? cubit.clearSideA : null,
    );
    final sideB = _DatabaseSideCard(
      label: 'Database B',
      path: state.dbB?.filePath,
      onPickFile: canPick ? () => _pick(context, sideA: false, folder: false) : null,
      onPickFolder: canPick ? () => _pick(context, sideA: false, folder: true) : null,
      onClear: state.dbB != null ? cubit.clearSideB : null,
    );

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
          if (!canPick)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                'Picking a second database is only available in the standalone console.',
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13),
              ),
            ),
          AnimatedLanding(
            delay: const Duration(milliseconds: 80),
            child: compact
                ? Column(children: [sideA, const SizedBox(height: 12), sideB])
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: sideA),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 48),
                        child: Column(
                          children: [
                            Icon(Icons.compare_arrows_rounded, color: Theme.of(context).colorScheme.primary),
                            const SizedBox(height: 8),
                            if (state.canCompare && !state.aUsesPrimary)
                              IconButton.filledTonal(
                                onPressed: cubit.swapSides,
                                icon: const Icon(Icons.swap_horiz_rounded),
                                tooltip: 'Swap A ↔ B',
                              ),
                          ],
                        ),
                      ),
                      Expanded(child: sideB),
                    ],
                  ),
          ),
          if (!state.canCompare && canPick)
            AnimatedLanding(
              delay: const Duration(milliseconds: 120),
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  state.dbA == null
                      ? 'Select both Database A and Database B to run the comparison.'
                      : 'Database A uses the open database — pick Database B, or a different file for A.',
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13),
                ),
              ),
            ),
          if (state.canCompare)
            AnimatedLanding(
              delay: const Duration(milliseconds: 120),
              child: Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    onPressed: state.loading ? null : cubit.run,
                    icon: state.loading
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.play_arrow_rounded),
                    label: Text(state.result == null ? 'Run compare' : 'Re-run compare'),
                  ),
                ),
              ),
            ),
          if (state.error != null)
            AnimatedLanding(
              child: Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Material(
                  color: Theme.of(context).colorScheme.errorContainer.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(14),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: SelectableText(
                      state.error!,
                      style: TextStyle(color: Theme.of(context).colorScheme.onErrorContainer),
                    ),
                  ),
                ),
              ),
            ),
          if (state.loading && state.result == null)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (state.result != null && state.dbA != null && state.dbB != null)
            AnimatedLanding(
              delay: const Duration(milliseconds: 160),
              child: CompareTablesPanel(
                key: ObjectKey(state.result),
                result: state.result!,
                dbA: state.dbA!,
                dbB: state.dbB!,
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
    this.onPickFile,
    this.onPickFolder,
    this.onClear,
    this.usesPrimary = false,
  });

  final String label;
  final String? path;
  final bool usesPrimary;
  final VoidCallback? onPickFile;
  final VoidCallback? onPickFolder;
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
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: StatusBadge(ok: true, label: 'Open database'),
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
            if (onPickFile != null || onPickFolder != null) ...[
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (onPickFile != null)
                    FilledButton.tonalIcon(
                      onPressed: onPickFile,
                      icon: const Icon(Icons.insert_drive_file_outlined, size: 18),
                      label: const Text('pos.sqlite'),
                    ),
                  if (onPickFolder != null)
                    OutlinedButton.icon(
                      onPressed: onPickFolder,
                      icon: const Icon(Icons.folder_open_rounded, size: 18),
                      label: const Text('ZaadPOS folder'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
