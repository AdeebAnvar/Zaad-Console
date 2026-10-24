import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../core/db/pos_db_locator.dart';
import 'common.dart';

/// Databases found by [PosDbLocator], each with an Open action.
class DetectedDatabasesList extends StatelessWidget {
  const DetectedDatabasesList({
    super.key,
    required this.databases,
    required this.onOpen,
    this.onRescan,
    this.openPath,
  });

  final List<DetectedPosDb> databases;
  final ValueChanged<String> onOpen;
  final VoidCallback? onRescan;

  /// Path of the database already open, marked instead of offering Open.
  final String? openPath;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.travel_explore_rounded,
                  size: 20,
                  color: scheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    databases.isEmpty
                        ? 'No ZaadPOS database found on this device'
                        : 'Found on this device',
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (onRescan != null)
                  IconButton(
                    onPressed: onRescan,
                    icon: const Icon(Icons.refresh_rounded),
                    tooltip: 'Search again',
                  ),
              ],
            ),
            if (databases.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 4),
                child: Text(
                  'Checked the folders ZaadPOS uses (Documents\\ZaadPOS, AppData). '
                  'Pick the file or folder manually below.',
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
              ),
            for (final (i, db) in databases.indexed) ...[
              if (i > 0) const Divider(height: 1),
              _DetectedRow(
                db: db,
                primary: i == 0,
                isOpen: openPath != null && p.equals(openPath!, db.dbPath),
                onOpen: () => onOpen(db.dbPath),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DetectedRow extends StatelessWidget {
  const _DetectedRow({
    required this.db,
    required this.primary,
    required this.isOpen,
    required this.onOpen,
  });

  final DetectedPosDb db;
  final bool primary;
  final bool isOpen;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final modified = db.modified.toLocal();
    final stamp =
        '${modified.year}-${_pad(modified.month)}-${_pad(modified.day)} '
        '${_pad(modified.hour)}:${_pad(modified.minute)}';

    final Widget action;
    if (isOpen) {
      action = const StatusBadge(ok: true, label: 'Open');
    } else if (primary) {
      action = FilledButton(onPressed: onOpen, child: const Text('Open'));
    } else {
      action = OutlinedButton(onPressed: onOpen, child: const Text('Open'));
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText(
                  db.dbPath,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${db.source} · ${formatBytes(db.sizeBytes)} · modified $stamp',
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          action,
        ],
      ),
    );
  }

  static String _pad(int n) => n.toString().padLeft(2, '0');
}
