import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'pos_db.dart';
import 'table_compare.dart';
import 'schema_helpers.dart';
import 'zaad_tables.dart';

class HealthSummary {
  const HealthSummary({
    required this.terminalRole,
    required this.roleSource,
    required this.branchId,
    required this.sessionUserRole,
    required this.orderCount,
    required this.activeItemCount,
    required this.categoryCount,
    required this.dbFileSizeBytes,
    required this.lastOrderCreatedAt,
    required this.lastSyncLabel,
    required this.backupInfo,
    this.catalogItemsNote,
  });

  final String terminalRole;
  final String roleSource;
  final int? branchId;
  final String? sessionUserRole;
  final int orderCount;
  final int activeItemCount;
  final int categoryCount;
  final int dbFileSizeBytes;
  final String? lastOrderCreatedAt;
  final String? lastSyncLabel;
  final BackupFolderInfo? backupInfo;
  final String? catalogItemsNote;
}

class BackupFolderInfo {
  const BackupFolderInfo({
    required this.path,
    required this.gzCount,
    required this.sidecarCount,
    required this.newestBackupDate,
  });

  final String path;
  final int gzCount;
  final int sidecarCount;
  final DateTime? newestBackupDate;
}

class DiagnosticCheck {
  const DiagnosticCheck({
    required this.id,
    required this.title,
    required this.count,
    required this.isOk,
    required this.details,
  });

  final String id;
  final String title;
  final int count;
  final bool isOk;
  final List<Map<String, String>> details;
}

class CompareResult {
  const CompareResult({
    required this.leftLabel,
    required this.rightLabel,
    required this.leftOrderCount,
    required this.rightOrderCount,
    required this.leftActiveItems,
    required this.rightActiveItems,
    required this.onlyInLeftItemIds,
    required this.onlyInRightItemIds,
    required this.collidingServerOrderIds,
    required this.tables,
  });

  final String leftLabel;
  final String rightLabel;
  final int leftOrderCount;
  final int rightOrderCount;
  final int leftActiveItems;
  final int rightActiveItems;
  final List<int> onlyInLeftItemIds;
  final List<int> onlyInRightItemIds;
  final List<Map<String, String>> collidingServerOrderIds;
  final List<TableCompareSection> tables;
}

abstract final class DiagnosticQueries {
  static HealthSummary health(PosDb db) {
    final orderCount = db.scalarInt('SELECT COUNT(*) FROM ${ZaadTables.orders}') ?? 0;
    final activeItems = SchemaHelper.countCatalogItems(db);
    final categoryCount = db.tableExists(ZaadTables.categories)
        ? db.scalarInt('SELECT COUNT(*) FROM ${ZaadTables.categories}') ?? 0
        : 0;

    final branchId = db.tableExists(ZaadTables.sessions) &&
            db.hasColumn(ZaadTables.sessions, SessionsCols.branchId)
        ? db.scalarInt(
            'SELECT ${SessionsCols.branchId} FROM ${ZaadTables.sessions} LIMIT 1',
          )
        : null;
    final sessionRole = db.tableExists(ZaadTables.sessions)
        ? db.scalarString(
            'SELECT ${SessionsCols.role} FROM ${ZaadTables.sessions} LIMIT 1',
          )
        : null;

    final roleGuess = _guessTerminalRole(db);
    final lastOrder = _formatTimestamp(
      db.scalarString(
        'SELECT ${OrdersCols.createdAt} FROM ${ZaadTables.orders} '
        'ORDER BY ${OrdersCols.createdAt} DESC LIMIT 1',
      ),
    );
    final lastSync = _lastSyncLabel(db);

    BackupFolderInfo? backup;
    if (db.zaadFolderPath != null) {
      backup = _scanBackupFolder(p.join(db.zaadFolderPath!, 'backup'));
    }

    return HealthSummary(
      terminalRole: roleGuess.role,
      roleSource: roleGuess.source,
      branchId: branchId,
      sessionUserRole: sessionRole,
      orderCount: orderCount,
      activeItemCount: activeItems,
      categoryCount: categoryCount,
      dbFileSizeBytes: db.fileSizeBytes,
      lastOrderCreatedAt: lastOrder,
      lastSyncLabel: lastSync,
      backupInfo: backup,
      catalogItemsNote: SchemaHelper.catalogItemsNote(db),
    );
  }

  static ({String role, String source}) _guessTerminalRole(PosDb db) {
    final prefsRole = _roleFromNearbyPrefs(db.filePath);
    if (prefsRole != null) {
      return (role: prefsRole, source: 'SharedPreferences (pos_local_role)');
    }

    final outbox = db.tableExists(ZaadTables.syncOutbox)
        ? db.scalarInt(
            "SELECT COUNT(*) FROM ${ZaadTables.syncOutbox} "
            "WHERE ${SyncOutboxCols.status} != 'ACKED'",
          ) ?? 0
        : 0;
    final inboxUnapplied = db.tableExists(ZaadTables.syncInbox) &&
            db.hasColumn(ZaadTables.syncInbox, SyncInboxCols.applied)
        ? db.scalarInt(
            'SELECT COUNT(*) FROM ${ZaadTables.syncInbox} WHERE applied = 0',
          ) ?? 0
        : 0;
    final hubPending = db.hasColumn(ZaadTables.orders, OrdersCols.hubSyncPending)
        ? db.scalarInt(
            "SELECT COUNT(*) FROM ${ZaadTables.orders} WHERE ${OrdersCols.hubSyncPending} = 1",
          ) ?? 0
        : 0;

    if (outbox > inboxUnapplied && outbox > 5) {
      return (role: 'SUB (heuristic)', source: 'High unsynced outbox vs inbox');
    }
    if (inboxUnapplied > outbox && inboxUnapplied > 5) {
      return (role: 'MAIN (heuristic)', source: 'Inbound inbox backlog pattern');
    }
    if (hubPending > 0 && outbox > 0) {
      return (role: 'SUB (heuristic)', source: 'hub_sync_pending + outbox activity');
    }
    return (role: 'Unknown', source: 'No prefs in folder — open ZaadPOS folder or check role manually');
  }

  static String? _roleFromNearbyPrefs(String dbPath) {
    final candidates = <String>[
      p.join(p.dirname(p.dirname(dbPath)), 'shared_preferences.json'),
      p.join(p.dirname(dbPath), 'shared_preferences.json'),
    ];
    for (final path in candidates) {
      final file = File(path);
      if (!file.existsSync()) continue;
      try {
        final map = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
        final role = map['flutter.pos_local_role']?.toString().trim().toLowerCase();
        if (role == 'hub_sub') return 'SUB';
        if (role != null && role.isNotEmpty) return 'MAIN';
      } catch (_) {
        continue;
      }
    }
    return null;
  }

  static String? _lastSyncLabel(PosDb db) {
    if (db.tableExists(ZaadTables.syncMetaState)) {
      final pull = db.scalarString(
        "SELECT meta_value FROM ${ZaadTables.syncMetaState} "
        "WHERE meta_key = 'pull_last_synced_at' LIMIT 1",
      );
      if (pull != null && pull.trim().isNotEmpty) return pull.trim();
    }
    if (db.tableExists(ZaadTables.syncInbox) &&
        db.hasColumn(ZaadTables.syncInbox, SyncInboxCols.applied)) {
      final inbox = db.scalarString(
        'SELECT MAX(${SyncInboxCols.receivedAt}) FROM ${ZaadTables.syncInbox} WHERE applied = 1',
      );
      final formatted = _formatTimestamp(inbox);
      if (formatted != null) return 'Inbox: $formatted';
    }
    if (db.tableExists(ZaadTables.syncOutbox)) {
      final out = db.scalarString(
        "SELECT MAX(${SyncOutboxCols.createdAt}) FROM ${ZaadTables.syncOutbox} "
        "WHERE ${SyncOutboxCols.status} = 'ACKED'",
      );
      final formatted = _formatTimestamp(out);
      if (formatted != null) return 'Outbox ACK: $formatted';
    }
    return null;
  }

  static String? _formatTimestamp(Object? raw) {
    if (raw == null) return null;
    if (raw is int) {
      final ms = raw > 9999999999 ? raw : raw * 1000;
      return DateTime.fromMillisecondsSinceEpoch(ms).toLocal().toString();
    }
    final text = raw.toString().trim();
    if (text.isEmpty) return null;
    final asInt = int.tryParse(text);
    if (asInt != null) return _formatTimestamp(asInt);
    return text;
  }

  static BackupFolderInfo? _scanBackupFolder(String backupPath) {
    final dir = Directory(backupPath);
    if (!dir.existsSync()) return null;

    var gz = 0;
    var sidecars = 0;
    DateTime? newest;

    for (final entity in dir.listSync()) {
      if (entity is! File) continue;
      final name = p.basename(entity.path).toLowerCase();
      if (name.endsWith('.db.gz')) {
        gz++;
        final modified = entity.lastModifiedSync();
        if (newest == null || modified.isAfter(newest)) newest = modified;
      }
      if (name.endsWith('.meta.json')) sidecars++;
    }

    return BackupFolderInfo(
      path: backupPath,
      gzCount: gz,
      sidecarCount: sidecars,
      newestBackupDate: newest,
    );
  }

  static Future<List<DiagnosticCheck>> runAll(PosDb db) async {
    return <DiagnosticCheck>[
      _stuckInbox(db),
      _duplicateServerOrderIds(db),
      _missingInvoiceOrPickup(db),
      _unsyncedBacklog(db),
      _catalogChecks(db),
    ];
  }

  static DiagnosticCheck _stuckInbox(PosDb db) {
    if (!db.tableExists(ZaadTables.syncInbox) ||
        !db.hasColumn(ZaadTables.syncInbox, SyncInboxCols.applied)) {
      return const DiagnosticCheck(
        id: 'stuck_inbox',
        title: 'Stuck sync inbox (applied=0)',
        count: 0,
        isOk: true,
        details: [],
      );
    }

    final rows = db.selectRows(
      'SELECT ${SyncInboxCols.id}, ${SyncInboxCols.type}, ${SyncInboxCols.receivedAt}, '
      '${SyncInboxCols.payload}, ${SyncInboxCols.rawEnvelope} '
      'FROM ${ZaadTables.syncInbox} WHERE applied = 0 '
      'ORDER BY ${SyncInboxCols.receivedAt}',
    );

    final details = rows.map((r) {
      return <String, String>{
        'type': '${r[SyncInboxCols.type]}',
        'received_at': _formatTimestamp(r[SyncInboxCols.receivedAt]) ?? '',
        'invoice': _invoiceFromPayload(
          r[SyncInboxCols.payload]?.toString(),
          r[SyncInboxCols.rawEnvelope]?.toString(),
        ),
        'id': '${r[SyncInboxCols.id]}',
      };
    }).toList();

    return DiagnosticCheck(
      id: 'stuck_inbox',
      title: 'Stuck sync inbox (applied=0)',
      count: rows.length,
      isOk: rows.isEmpty,
      details: details,
    );
  }

  static DiagnosticCheck _duplicateServerOrderIds(PosDb db) {
    if (!db.hasColumn(ZaadTables.orders, OrdersCols.serverOrderId)) {
      return const DiagnosticCheck(
        id: 'dup_server_order_id',
        title: 'Duplicate server_order_id',
        count: 0,
        isOk: true,
        details: [],
      );
    }

    final rows = db.selectRows(
      '''
SELECT ${OrdersCols.serverOrderId} AS sid, COUNT(*) AS cnt,
       GROUP_CONCAT(${OrdersCols.id}) AS order_ids,
       GROUP_CONCAT(${OrdersCols.invoiceNumber}) AS invoices
FROM ${ZaadTables.orders}
WHERE ${OrdersCols.serverOrderId} IS NOT NULL AND TRIM(${OrdersCols.serverOrderId}) <> ''
GROUP BY ${OrdersCols.serverOrderId}
HAVING COUNT(*) > 1
''',
    );

    final details = rows
        .map(
          (r) => <String, String>{
            'server_order_id': '${r['sid']}',
            'count': '${r['cnt']}',
            'order_ids': '${r['order_ids']}',
            'invoices': '${r['invoices']}',
          },
        )
        .toList();

    return DiagnosticCheck(
      id: 'dup_server_order_id',
      title: 'Duplicate server_order_id',
      count: rows.length,
      isOk: rows.isEmpty,
      details: details,
    );
  }

  static DiagnosticCheck _missingInvoiceOrPickup(PosDb db) {
    final hasPickup = db.selectRows(
      "PRAGMA table_info('${ZaadTables.orders}')",
    ).any((r) => r['name'] == OrdersCols.pickupToken);

    final missingInvoice = db.selectRows(
      '''
SELECT ${OrdersCols.id}, ${OrdersCols.invoiceNumber}, ${OrdersCols.createdAt}
FROM ${ZaadTables.orders}
WHERE ${OrdersCols.invoiceNumber} IS NULL OR TRIM(${OrdersCols.invoiceNumber}) = ''
ORDER BY ${OrdersCols.id} DESC
LIMIT 200
''',
    );

    final missingPickup = hasPickup
        ? db.selectRows(
            '''
SELECT ${OrdersCols.id}, ${OrdersCols.invoiceNumber}, ${OrdersCols.pickupToken}
FROM ${ZaadTables.orders}
WHERE ${OrdersCols.pickupToken} IS NULL
ORDER BY ${OrdersCols.id} DESC
LIMIT 200
''',
          )
        : <Map<String, Object?>>[];

    final details = <Map<String, String>>[
      ...missingInvoice.map(
        (r) => <String, String>{
          'issue': 'missing invoice_number',
          'order_id': '${r[OrdersCols.id]}',
          'invoice': '${r[OrdersCols.invoiceNumber]}',
          'created_at': _formatTimestamp(r[OrdersCols.createdAt]) ?? '',
        },
      ),
      ...missingPickup.map(
        (r) => <String, String>{
          'issue': 'missing pickup_token',
          'order_id': '${r[OrdersCols.id]}',
          'invoice': '${r[OrdersCols.invoiceNumber]}',
          'pickup_token': '${r[OrdersCols.pickupToken]}',
        },
      ),
    ];

    return DiagnosticCheck(
      id: 'missing_invoice_pickup',
      title: 'Orders missing invoice_number or pickup_token',
      count: details.length,
      isOk: details.isEmpty,
      details: details,
    );
  }

  static DiagnosticCheck _unsyncedBacklog(PosDb db) {
    final outbox = db.tableExists(ZaadTables.syncOutbox)
        ? db.scalarInt(
            "SELECT COUNT(*) FROM ${ZaadTables.syncOutbox} "
            "WHERE ${SyncOutboxCols.status} != 'ACKED'",
          ) ?? 0
        : 0;
    final unsyncedLogs = db.tableExists(ZaadTables.orderLogs) &&
            db.hasColumn(ZaadTables.orderLogs, 'synced')
        ? db.scalarInt(
            'SELECT COUNT(*) FROM ${ZaadTables.orderLogs} WHERE synced = 0',
          ) ?? 0
        : 0;

    final details = <Map<String, String>>[
      if (outbox > 0) {'metric': 'sync_outbox not ACKED', 'count': '$outbox'},
      if (unsyncedLogs > 0) {'metric': 'order_logs synced=0', 'count': '$unsyncedLogs'},
    ];

    final total = outbox + unsyncedLogs;
    return DiagnosticCheck(
      id: 'unsynced_backlog',
      title: 'Unsynced backlog (outbox + order_logs)',
      count: total,
      isOk: total == 0,
      details: details,
    );
  }

  static DiagnosticCheck _catalogChecks(PosDb db) {
    final active = SchemaHelper.countCatalogItems(db);
    final categories = db.tableExists(ZaadTables.categories)
        ? db.scalarInt('SELECT COUNT(*) FROM ${ZaadTables.categories}') ?? 0
        : 0;

    final orphanItems = db.tableExists(ZaadTables.categories)
        ? db.selectRows(
            '''
SELECT i.${ItemsCols.id}, i.${ItemsCols.name}, i.${ItemsCols.categoryId}
FROM ${ZaadTables.items} i
LEFT JOIN ${ZaadTables.categories} c ON c.id = i.${ItemsCols.categoryId}
${SchemaHelper.itemsAndClause(db, 'c.id IS NULL')}
ORDER BY i.${ItemsCols.id}
LIMIT 200
''',
          )
        : <Map<String, Object?>>[];

    final details = <Map<String, String>>[
      {'metric': 'active items', 'count': '$active'},
      {'metric': 'categories', 'count': '$categories'},
      if (SchemaHelper.catalogItemsNote(db) case final note?) {'note': note},
      ...orphanItems.map(
        (r) => <String, String>{
          'orphan_item_id': '${r[ItemsCols.id]}',
          'name': '${r[ItemsCols.name]}',
          'category_id': '${r[ItemsCols.categoryId]}',
        },
      ),
    ];

    return DiagnosticCheck(
      id: 'catalog',
      title: 'Catalog integrity',
      count: orphanItems.length,
      isOk: orphanItems.isEmpty,
      details: details,
    );
  }

  static List<Map<String, Object?>> listAllOrders(PosDb db, {int limit = 500}) {
    return db.selectRows(
      '''
SELECT * FROM ${ZaadTables.orders}
ORDER BY ${OrdersCols.createdAt} DESC
LIMIT ?
''',
      [limit],
    );
  }

  static List<Map<String, Object?>> searchOrders(PosDb db, String query) {
    final q = query.trim();
    if (q.isEmpty) return listAllOrders(db);

    final byId = int.tryParse(q);
    if (byId != null) {
      return db.selectRows(
        'SELECT * FROM ${ZaadTables.orders} WHERE ${OrdersCols.id} = ?',
        [byId],
      );
    }

    return db.selectRows(
      '''
SELECT * FROM ${ZaadTables.orders}
WHERE ${OrdersCols.invoiceNumber} LIKE ?
ORDER BY ${OrdersCols.createdAt} DESC
LIMIT 50
''',
      ['%$q%'],
    );
  }

  static Map<String, Object?>? orderDetail(PosDb db, int orderId) {
    final rows = db.selectRows(
      'SELECT * FROM ${ZaadTables.orders} WHERE ${OrdersCols.id} = ?',
      [orderId],
    );
    if (rows.isEmpty) return null;

    final order = Map<String, Object?>.from(rows.first);
    final hubMeta = order[OrdersCols.hubMetadata]?.toString();
    if (hubMeta != null && hubMeta.trim().isNotEmpty) {
      try {
        order['_hub_metadata_parsed'] = jsonDecode(hubMeta);
      } catch (_) {
        order['_hub_metadata_parsed'] = hubMeta;
      }
    }

    if (db.tableExists(ZaadTables.orderLogs) && db.hasColumn(ZaadTables.orderLogs, 'synced')) {
      order['_order_logs'] = db.selectRows(
        'SELECT id, created_at, synced, order_json FROM ${ZaadTables.orderLogs} '
        "WHERE order_json LIKE ? ORDER BY created_at",
        ['%"id":$orderId%'],
      );
    }

    return order;
  }

  static CompareResult compare(PosDb left, PosDb right) {
    final leftIds = SchemaHelper.activeItemIds(left);
    final rightIds = SchemaHelper.activeItemIds(right);

    final onlyLeft = leftIds.difference(rightIds).toList()..sort();
    final onlyRight = rightIds.difference(leftIds).toList()..sort();

    final leftOrders = left.scalarInt('SELECT COUNT(*) FROM ${ZaadTables.orders}') ?? 0;
    final rightOrders = right.scalarInt('SELECT COUNT(*) FROM ${ZaadTables.orders}') ?? 0;
    final leftActive = SchemaHelper.countCatalogItems(left);
    final rightActive = SchemaHelper.countCatalogItems(right);

    final collisions = _serverOrderIdCollisions(left, right);
    final tableSections = TableCompare.compareAll(left, right);

    return CompareResult(
      leftLabel: p.basename(left.filePath),
      rightLabel: p.basename(right.filePath),
      leftOrderCount: leftOrders,
      rightOrderCount: rightOrders,
      leftActiveItems: leftActive,
      rightActiveItems: rightActive,
      onlyInLeftItemIds: onlyLeft,
      onlyInRightItemIds: onlyRight,
      collidingServerOrderIds: collisions,
      tables: tableSections,
    );
  }

  static List<Map<String, String>> _serverOrderIdCollisions(PosDb a, PosDb b) {
    if (!a.hasColumn(ZaadTables.orders, OrdersCols.serverOrderId) ||
        !b.hasColumn(ZaadTables.orders, OrdersCols.serverOrderId)) {
      return [];
    }

    final aRows = a.selectRows(
      '''
SELECT ${OrdersCols.serverOrderId} AS sid,
       GROUP_CONCAT(${OrdersCols.invoiceNumber}) AS invoices
FROM ${ZaadTables.orders}
WHERE ${OrdersCols.serverOrderId} IS NOT NULL AND TRIM(${OrdersCols.serverOrderId}) <> ''
GROUP BY ${OrdersCols.serverOrderId}
''',
    );
    final bMap = <String, String>{};
    for (final r in b.selectRows(
      '''
SELECT ${OrdersCols.serverOrderId} AS sid,
       GROUP_CONCAT(${OrdersCols.invoiceNumber}) AS invoices
FROM ${ZaadTables.orders}
WHERE ${OrdersCols.serverOrderId} IS NOT NULL AND TRIM(${OrdersCols.serverOrderId}) <> ''
GROUP BY ${OrdersCols.serverOrderId}
''',
    )) {
      bMap['${r['sid']}'] = '${r['invoices']}';
    }

    final hits = <Map<String, String>>[];
    for (final r in aRows) {
      final sid = '${r['sid']}';
      if (bMap.containsKey(sid)) {
        hits.add(<String, String>{
          'server_order_id': sid,
          'left_invoices': '${r['invoices']}',
          'right_invoices': bMap[sid] ?? '',
        });
      }
    }
    return hits;
  }

  static String _invoiceFromPayload(String? payloadJson, String? rawEnvelope) {
    for (final source in <String?>[payloadJson, rawEnvelope]) {
      if (source == null || source.trim().isEmpty) continue;
      try {
        final decoded = jsonDecode(source);
        final invoice = _findInvoiceInJson(decoded);
        if (invoice != null && invoice.isNotEmpty) return invoice;
      } catch (_) {
        continue;
      }
    }
    return '';
  }

  static String? _findInvoiceInJson(Object? node) {
    if (node is Map) {
      for (final key in ['invoice_number', 'invoiceNumber', 'invoice']) {
        final v = node[key];
        if (v != null && v.toString().trim().isNotEmpty) return v.toString().trim();
      }
      for (final v in node.values) {
        final found = _findInvoiceInJson(v);
        if (found != null) return found;
      }
    } else if (node is List) {
      for (final v in node) {
        final found = _findInvoiceInJson(v);
        if (found != null) return found;
      }
    }
    return null;
  }
}
