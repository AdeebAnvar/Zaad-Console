import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:path/path.dart' as p;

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
  bool _editingZaad = false;
  bool _editingPos = false;
  late final TextEditingController _zaadController;
  late final TextEditingController _posController;

  @override
  void initState() {
    super.initState();
    final config = context.read<ConsoleConfig>();
    final session = context.read<ConsoleSessionCubit>().state;
    _zaadController = TextEditingController(
      text: session.paths?.root ?? config.zaadPosDir ?? '',
    );
    _posController = TextEditingController(
      text: session.paths?.posInstallDir ?? config.posInstallDir ?? '',
    );
  }

  @override
  void dispose() {
    _zaadController.dispose();
    _posController.dispose();
    super.dispose();
  }

  Future<void> _pick(BuildContext context, Future<String?> Function(ConsoleFilePicker) pick) async {
    final picker = context.read<ConsoleConfig>().filePicker;
    if (picker == null) return;
    final path = await pick(picker);
    if (path != null && context.mounted) {
      await context.read<ConsoleSessionCubit>().open(path);
    }
  }

  Future<void> _applyZaadPath() async {
    final path = _zaadController.text.trim();
    if (path.isEmpty) return;
    setState(() => _editingZaad = false);
    await context.read<ConsoleSessionCubit>().open(
          path,
          posInstallDir: _posController.text.trim().isEmpty ? null : _posController.text.trim(),
        );
  }

  Future<void> _applyPosPath() async {
    final zaad = _zaadController.text.trim();
    if (zaad.isEmpty) return;
    setState(() => _editingPos = false);
    await context.read<ConsoleSessionCubit>().open(
          zaad,
          posInstallDir: _posController.text.trim().isEmpty ? null : _posController.text.trim(),
        );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<ConsoleSessionCubit>().state;
    final config = context.read<ConsoleConfig>();
    final scheme = Theme.of(context).colorScheme;
    final db = state.db;
    final canEditPaths = config.allowPathEdit || config.canPickFiles;

    if (state.paths != null) {
      if (!_editingZaad && _zaadController.text != state.paths!.root) {
        _zaadController.text = state.paths!.root;
      }
      final pos = state.paths!.posInstallDir ?? config.posInstallDir ?? '';
      if (!_editingPos && _posController.text != pos) {
        _posController.text = pos;
      }
    }

    return ResponsivePage(
      child: ListView(
        padding: context.pagePadding,
        children: [
          AnimatedLanding(
            child: PageHeader(
              icon: Icons.folder_open_rounded,
              title: 'Database',
              subtitle: 'ZaadPOS data folder and POS install folder. Click a path to correct it.',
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
          AnimatedLanding(
            delay: const Duration(milliseconds: 90),
            child: InfoCard(
              icon: Icons.folder_special_outlined,
              title: 'Folders',
              children: [
                _PathEditor(
                  label: 'ZaadPOS folder',
                  hint: 'DB, media, logs, backups',
                  controller: _zaadController,
                  editing: _editingZaad,
                  canEdit: canEditPaths,
                  onEdit: () => setState(() => _editingZaad = true),
                  onSubmit: _applyZaadPath,
                  onBrowse: config.filePicker == null
                      ? null
                      : () async {
                          final path = await config.filePicker!.pickFolder(
                            dialogTitle: 'Select ZaadPOS folder',
                          );
                          if (path == null) return;
                          _zaadController.text = path;
                          await _applyZaadPath();
                        },
                ),
                const SizedBox(height: 12),
                _PathEditor(
                  label: 'POS folder',
                  hint: 'Application install, hub, hub logs',
                  controller: _posController,
                  editing: _editingPos,
                  canEdit: canEditPaths,
                  onEdit: () => setState(() => _editingPos = true),
                  onSubmit: _applyPosPath,
                  onBrowse: config.filePicker == null
                      ? null
                      : () async {
                          final path = await config.filePicker!.pickFolder(
                            dialogTitle: 'Select POS folder',
                          );
                          if (path == null) return;
                          _posController.text = path;
                          await _applyPosPath();
                        },
                ),
              ],
            ),
          ),
          if (config.canPickFiles)
            AnimatedLanding(
              delay: const Duration(milliseconds: 100),
              child: Padding(
                padding: const EdgeInsets.only(top: 16, bottom: 16),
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
                    if (state.paths?.posInstallDir != null)
                      InfoRow(label: 'POS folder', value: state.paths!.posInstallDir!),
                    if (state.paths?.backupPath != null)
                      InfoRow(label: 'Backup folder', value: state.paths!.backupPath!),
                    if (state.paths?.mediaPath != null)
                      InfoRow(label: 'Media folder', value: state.paths!.mediaPath!),
                    if (state.paths?.exportsPath != null)
                      InfoRow(label: 'Exports folder', value: state.paths!.exportsPath!),
                    if (state.paths?.printsPath != null)
                      InfoRow(label: 'Prints folder', value: state.paths!.printsPath!),
                    InfoRow(
                      label: 'WAL sidecar',
                      value: db.hasWalSidecar ? 'present (read-only snapshot)' : 'none',
                    ),
                    InfoRow(
                      label: 'Access',
                      value: db.readOnly ? 'read-only' : 'edit unlocked',
                    ),
                  ],
                ),
              ),
            ),
          if (state.paths?.backupFiles.isNotEmpty == true)
            AnimatedLanding(
              delay: const Duration(milliseconds: 220),
              child: Padding(
                padding: const EdgeInsets.only(top: 16),
                child: InfoCard(
                  icon: Icons.backup_outlined,
                  title: 'Backup review',
                  children: [
                    InfoRow(label: 'Files', value: '${state.paths!.backupFiles.length}'),
                    for (final file in state.paths!.backupFiles.take(12))
                      InfoRow(label: p.basename(file), value: file),
                  ],
                ),
              ),
            ),
          if (state.paths?.mediaFiles.isNotEmpty == true)
            AnimatedLanding(
              delay: const Duration(milliseconds: 240),
              child: Padding(
                padding: const EdgeInsets.only(top: 16),
                child: InfoCard(
                  icon: Icons.image_outlined,
                  title: 'Media',
                  children: [
                    InfoRow(label: 'Files shown', value: '${state.paths!.mediaFiles.length}'),
                    const SizedBox(height: 12),
                    _MediaGallery(files: state.paths!.mediaFiles),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MediaGallery extends StatelessWidget {
  const _MediaGallery({required this.files});

  final List<String> files;

  static const _imageExts = {'.jpg', '.jpeg', '.png', '.gif', '.webp', '.bmp'};

  bool _isImage(String path) => _imageExts.contains(p.extension(path).toLowerCase());

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final file in files)
          _MediaThumb(
            path: file,
            isImage: _isImage(file),
            onTap: () => _preview(context, file),
          ),
      ],
    );
  }

  Future<void> _preview(BuildContext context, String path) {
    final name = p.basename(path);
    return showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720, maxHeight: 640),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: _isImage(path)
                      ? InteractiveViewer(
                          child: Image.file(
                            File(path),
                            fit: BoxFit.contain,
                            errorBuilder: (_, _, _) => const _MediaFallback(icon: Icons.broken_image_outlined),
                          ),
                        )
                      : const _MediaFallback(icon: Icons.insert_drive_file_outlined),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MediaThumb extends StatelessWidget {
  const _MediaThumb({
    required this.path,
    required this.isImage,
    required this.onTap,
  });

  final String path;
  final bool isImage;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 112,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: ColoredBox(
                color: scheme.surfaceContainerHighest,
                child: SizedBox(
                  height: 96,
                  child: isImage
                      ? Image.file(
                          File(path),
                          fit: BoxFit.cover,
                          cacheWidth: 224,
                          errorBuilder: (_, _, _) =>
                              const _MediaFallback(icon: Icons.broken_image_outlined),
                        )
                      : const _MediaFallback(icon: Icons.insert_drive_file_outlined),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              p.basename(path),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _MediaFallback extends StatelessWidget {
  const _MediaFallback({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Icon(icon, color: Theme.of(context).colorScheme.onSurfaceVariant),
    );
  }
}

class _PathEditor extends StatelessWidget {
  const _PathEditor({
    required this.label,
    required this.hint,
    required this.controller,
    required this.editing,
    required this.canEdit,
    required this.onEdit,
    required this.onSubmit,
    this.onBrowse,
  });

  final String label;
  final String hint;
  final TextEditingController controller;
  final bool editing;
  final bool canEdit;
  final VoidCallback onEdit;
  final Future<void> Function() onSubmit;
  final Future<void> Function()? onBrowse;

  @override
  Widget build(BuildContext context) {
    if (!editing) {
      return InkWell(
        onTap: canEdit ? onEdit : null,
        child: InfoRow(
          label: label,
          value: controller.text.isEmpty ? '—' : controller.text,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            hintText: hint,
            isDense: true,
            suffixIcon: onBrowse == null
                ? null
                : IconButton(
                    tooltip: 'Browse',
                    icon: const Icon(Icons.folder_open, size: 18),
                    onPressed: onBrowse,
                  ),
          ),
          onSubmitted: (_) => onSubmit(),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(onPressed: onSubmit, child: const Text('Open this path')),
        ),
      ],
    );
  }
}
