import 'pos_db.dart';
import 'table_browser.dart';

/// How rows are matched between database A and B.
enum MatchScope {
  auto,
  id,
  serverOrderId,
  invoiceNumber,
  eventId,
  pickupToken,
  custom,
}

extension MatchScopeLabel on MatchScope {
  String get label => switch (this) {
        MatchScope.auto => 'Auto (id → event_id → uuid → invoice_number)',
        MatchScope.id => 'Primary key (id)',
        MatchScope.serverOrderId => 'server_order_id',
        MatchScope.invoiceNumber => 'invoice_number',
        MatchScope.eventId => 'event_id',
        MatchScope.pickupToken => 'pickup_token',
        MatchScope.custom => 'Custom column…',
      };

  String? get fixedColumn => switch (this) {
        MatchScope.id => 'id',
        MatchScope.serverOrderId => 'server_order_id',
        MatchScope.invoiceNumber => 'invoice_number',
        MatchScope.eventId => 'event_id',
        MatchScope.pickupToken => 'pickup_token',
        _ => null,
      };
}

/// Which rows to show in the compare list.
enum RowFilterMode {
  all,
  matchesOnly,
  differencesOnly,
}

extension RowFilterModeLabel on RowFilterMode {
  String get label => switch (this) {
        RowFilterMode.all => 'Show all rows',
        RowFilterMode.matchesOnly => 'Show only matches',
        RowFilterMode.differencesOnly => 'Show only differences',
      };
}

enum CompareRowCategory { onlyA, onlyB, matched }

class TableCompareOptions {
  const TableCompareOptions({
    this.scope = MatchScope.auto,
    this.customColumn,
    this.perTableKeyColumn = const {},
  });

  final MatchScope scope;
  final String? customColumn;
  final Map<String, String> perTableKeyColumn;
}

class TableCompareSection {
  const TableCompareSection({
    required this.tableName,
    required this.keyColumn,
    required this.leftCount,
    required this.rightCount,
    required this.leftKeys,
    required this.rightKeys,
    required this.matchedKeys,
    required this.onlyInLeft,
    required this.onlyInRight,
    required this.existsInLeft,
    required this.existsInRight,
    required this.columns,
    required this.matchedWithDiffs,
  });

  final String tableName;
  final String? keyColumn;
  final int leftCount;
  final int rightCount;
  final List<String> leftKeys;
  final List<String> rightKeys;
  final Set<String> matchedKeys;
  final List<String> onlyInLeft;
  final List<String> onlyInRight;
  final bool existsInLeft;
  final bool existsInRight;
  final List<String> columns;
  /// Keys present in both DBs where at least one column value differs.
  final Set<String> matchedWithDiffs;

  int get matchCount => matchedKeys.length;
  int get diffCount => matchedWithDiffs.length;
  bool get canCompareByKey => keyColumn != null;
}

abstract final class TableCompare {
  static const _maxKeysPerSide = 5000;

  static List<TableCompareSection> compareAll(
    PosDb left,
    PosDb right, {
    TableCompareOptions options = const TableCompareOptions(),
  }) {
    final leftTables = TableBrowser.listTables(left).map((t) => t.name).toSet();
    final rightTables = TableBrowser.listTables(right).map((t) => t.name).toSet();
    final allTables = {...leftTables, ...rightTables}.toList()..sort();

    return [
      for (final name in allTables)
        compareTable(
          left,
          right,
          name,
          options: options,
          existsInLeft: leftTables.contains(name),
          existsInRight: rightTables.contains(name),
        ),
    ];
  }

  static TableCompareSection compareTable(
    PosDb left,
    PosDb right,
    String table, {
    TableCompareOptions options = const TableCompareOptions(),
    required bool existsInLeft,
    required bool existsInRight,
  }) {
    final override = options.perTableKeyColumn[table];
    final keyCol = override ??
        resolveKeyColumn(
          existsInLeft ? left : right,
          table,
          scope: options.scope,
          customColumn: options.customColumn,
        );

    if (keyCol == null) {
      return TableCompareSection(
        tableName: table,
        keyColumn: null,
        leftCount: existsInLeft ? _count(left, table) : 0,
        rightCount: existsInRight ? _count(right, table) : 0,
        leftKeys: const [],
        rightKeys: const [],
        matchedKeys: const {},
        onlyInLeft: const [],
        onlyInRight: const [],
        existsInLeft: existsInLeft,
        existsInRight: existsInRight,
        columns: const [],
        matchedWithDiffs: const {},
      );
    }

    final leftKeys = existsInLeft ? _loadKeys(left, table, keyCol) : <String>[];
    final rightKeys = existsInRight ? _loadKeys(right, table, keyCol) : <String>[];

    final leftSet = leftKeys.toSet();
    final rightSet = rightKeys.toSet();
    final matched = leftSet.intersection(rightSet);
    final onlyLeft = leftKeys.where((k) => !rightSet.contains(k)).toList();
    final onlyRight = rightKeys.where((k) => !leftSet.contains(k)).toList();

    final columns = existsInLeft
        ? _columns(left, table)
        : existsInRight
            ? _columns(right, table)
            : <String>[];

    final matchedWithDiffs = <String>{};
    if (existsInLeft && existsInRight) {
      for (final key in matched) {
        final rowA = rowByKey(left, table, keyCol, key);
        final rowB = rowByKey(right, table, keyCol, key);
        if (diffColumns(rowA, rowB).isNotEmpty) {
          matchedWithDiffs.add(key);
        }
      }
    }

    return TableCompareSection(
      tableName: table,
      keyColumn: keyCol,
      leftCount: existsInLeft ? _count(left, table) : 0,
      rightCount: existsInRight ? _count(right, table) : 0,
      leftKeys: leftKeys,
      rightKeys: rightKeys,
      matchedKeys: matched,
      onlyInLeft: onlyLeft,
      onlyInRight: onlyRight,
      existsInLeft: existsInLeft,
      existsInRight: existsInRight,
      columns: columns,
      matchedWithDiffs: matchedWithDiffs,
    );
  }

  static String? resolveKeyColumn(
    PosDb db,
    String table, {
    MatchScope scope = MatchScope.auto,
    String? customColumn,
  }) {
    if (scope == MatchScope.custom) {
      if (customColumn != null && customColumn.isNotEmpty && db.hasColumn(table, customColumn)) {
        return customColumn;
      }
      return null;
    }

    final fixed = scope.fixedColumn;
    if (fixed != null && db.hasColumn(table, fixed)) return fixed;

    if (scope != MatchScope.auto) return null;

    return _autoKeyColumn(db, table);
  }

  static String? _autoKeyColumn(PosDb db, String table) {
    final lower = table.toLowerCase();

    // POS tables: prefer server-side identifiers over local id.
    if (lower == 'orders' || lower.endsWith('_orders')) {
      for (final c in ['server_order_id', 'invoice_number', 'event_id', 'pickup_token', 'id']) {
        if (db.hasColumn(table, c)) return c;
      }
    }

    for (final candidate in [
      'id',
      'event_id',
      'uuid',
      'server_order_id',
      'invoice_number',
      'pickup_token',
      'name',
    ]) {
      if (db.hasColumn(table, candidate)) return candidate;
    }

    final cols = _columns(db, table);
    return cols.isEmpty ? null : cols.first;
  }

  static List<String> diffColumns(
    Map<String, Object?>? left,
    Map<String, Object?>? right,
  ) {
    if (left == null || right == null) return const [];
    final allKeys = {...left.keys, ...right.keys};
    final changed = <String>[];
    for (final col in allKeys) {
      if (!_valuesEqual(left[col], right[col])) changed.add(col);
    }
    changed.sort();
    return changed;
  }

  static bool _valuesEqual(Object? a, Object? b) {
    if (a == null && b == null) return true;
    if (a == null || b == null) return false;
    return a.toString() == b.toString();
  }

  static List<String> filterKeys(
    List<String> keys, {
    required Set<String> matchedKeys,
    required Set<String> onlyLeft,
    required Set<String> onlyRight,
    required RowFilterMode mode,
    required String search,
    required Set<CompareRowCategory> categories,
  }) {
    final searchLower = search.trim().toLowerCase();
    return keys.where((key) {
      final cat = matchedKeys.contains(key)
          ? CompareRowCategory.matched
          : onlyLeft.contains(key)
              ? CompareRowCategory.onlyA
              : onlyRight.contains(key)
                  ? CompareRowCategory.onlyB
                  : null;
      if (cat == null || !categories.contains(cat)) return false;

      if (mode == RowFilterMode.matchesOnly && cat != CompareRowCategory.matched) {
        return false;
      }
      if (mode == RowFilterMode.differencesOnly) {
        if (cat == CompareRowCategory.matched) return false;
        if (cat != CompareRowCategory.onlyA && cat != CompareRowCategory.onlyB) return false;
      }

      if (searchLower.isNotEmpty && !key.toLowerCase().contains(searchLower)) {
        return false;
      }
      return true;
    }).toList();
  }

  static List<String> _columns(PosDb db, String table) {
    return db
        .selectRows("PRAGMA table_info('${_quote(table)}')")
        .map((r) => r['name']!.toString())
        .toList();
  }

  static int _count(PosDb db, String table) {
    return db.scalarInt('SELECT COUNT(*) FROM "${_quote(table)}"') ?? 0;
  }

  static List<String> _loadKeys(PosDb db, String table, String keyCol) {
    final quoted = _quote(table);
    final rows = db.selectRows(
      'SELECT DISTINCT "$keyCol" AS k FROM "$quoted" '
      'WHERE "$keyCol" IS NOT NULL '
      'ORDER BY k '
      'LIMIT $_maxKeysPerSide',
    );
    return rows.map((r) => r['k']!.toString()).toList();
  }

  static Map<String, Object?>? rowByKey(
    PosDb db,
    String table,
    String keyCol,
    String key,
  ) {
    final quoted = _quote(table);
    final rows = db.selectRows(
      'SELECT * FROM "$quoted" WHERE "$keyCol" = ? LIMIT 1',
      [key],
    );
    return rows.isEmpty ? null : rows.first;
  }

  static String _quote(String name) => name.replaceAll('"', '""');

  static String formatRowPreview(Map<String, Object?> row, {int maxLen = 80}) {
    final parts = <String>[];
    for (final entry in row.entries.take(6)) {
      final text = entry.value?.toString() ?? 'NULL';
      final clipped = text.length > maxLen ? '${text.substring(0, maxLen)}…' : text;
      parts.add('${entry.key}=$clipped');
    }
    return parts.join(' · ');
  }

  static String formatCellValue(Object? value, {int maxLen = 120}) {
    final text = value?.toString() ?? 'NULL';
    if (text.length <= maxLen) return text;
    return '${text.substring(0, maxLen)}…';
  }
}
