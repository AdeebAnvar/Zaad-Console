import 'pos_db.dart';
import 'zaad_tables.dart';

/// Legacy-safe SQL fragments — older pos.sqlite files may lack columns added in later ZaadPOS versions.
abstract final class SchemaHelper {
  static int countCatalogItems(PosDb db) {
    if (!db.tableExists(ZaadTables.items)) return 0;
    final filter = _itemsActiveFilter(db);
    return db.scalarInt(
      'SELECT COUNT(*) FROM ${ZaadTables.items}${filter.isEmpty ? '' : ' WHERE $filter'}',
    ) ?? 0;
  }

  static Set<int> activeItemIds(PosDb db) {
    if (!db.tableExists(ZaadTables.items)) return {};
    final filter = _itemsActiveFilter(db);
    final rows = db.selectRows(
      'SELECT ${ItemsCols.id} FROM ${ZaadTables.items}'
      '${filter.isEmpty ? '' : ' WHERE $filter'}',
    );
    return rows.map((r) => (r[ItemsCols.id] as num).toInt()).toSet();
  }

  /// `WHERE …` clause for catalog rows scoped to sale-visible items, or empty for legacy (all rows).
  static String itemsWhereClause(PosDb db, {String tableAlias = ''}) {
    final filter = _itemsActiveFilter(db, alias: tableAlias);
    return filter.isEmpty ? '' : 'WHERE $filter';
  }

  /// Appends active filter with AND when the column exists.
  static String itemsAndClause(PosDb db, String condition, {String tableAlias = 'i'}) {
    final filter = _itemsActiveFilter(db, alias: tableAlias);
    if (filter.isEmpty) return 'WHERE $condition';
    return 'WHERE $filter AND $condition';
  }

  static String? catalogItemsNote(PosDb db) {
    if (!db.tableExists(ZaadTables.items)) return null;
    if (db.hasColumn(ZaadTables.items, ItemsCols.active)) return null;
    return 'Legacy schema: items.active column missing — counting all item rows.';
  }

  static String _itemsActiveFilter(PosDb db, {String alias = ''}) {
    if (!db.hasColumn(ZaadTables.items, ItemsCols.active)) return '';
    final prefix = alias.isEmpty ? '' : '$alias.';
    return '$prefix${ItemsCols.active} = 1';
  }

  static int? scalarIfColumn(
    PosDb db,
    String table,
    String column,
    String sql,
  ) {
    if (!db.hasColumn(table, column)) return null;
    return db.scalarInt(sql);
  }
}
