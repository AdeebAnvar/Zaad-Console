import 'pos_db.dart';

class TableSummary {
  const TableSummary({required this.name, required this.rowCount});

  final String name;
  final int rowCount;
}

class TablePage {
  const TablePage({required this.columns, required this.rows, required this.totalRows, required this.offset, required this.limit});

  final List<String> columns;
  final List<Map<String, Object?>> rows;
  final int totalRows;
  final int offset;
  final int limit;

  bool get hasNext => offset + rows.length < totalRows;
  bool get hasPrevious => offset > 0;

  int get currentPage => totalRows == 0 ? 1 : (offset ~/ limit) + 1;

  int get totalPages => totalRows == 0 ? 1 : ((totalRows - 1) ~/ limit) + 1;
}

abstract final class TableBrowser {
  static List<TableSummary> listTables(PosDb db) {
    final names = db
        .selectRows(
          "SELECT name FROM sqlite_master "
          "WHERE type = 'table' AND name NOT LIKE 'sqlite_%' "
          'ORDER BY name',
        )
        .map((r) => r['name']!.toString())
        .toList();

    return [for (final name in names) TableSummary(name: name, rowCount: db.scalarInt('SELECT COUNT(*) FROM "${_quoteIdent(name)}"') ?? 0)];
  }

  static TablePage loadPage(PosDb db, String table, {int limit = 20, int offset = 0}) {
    if (!_tableExists(db, table)) {
      throw ArgumentError('Unknown table: $table');
    }

    final quoted = _quoteIdent(table);
    final totalRows = db.scalarInt('SELECT COUNT(*) FROM "$quoted"') ?? 0;
    final columns = db.selectRows("PRAGMA table_info('$quoted')").map((r) => r['name']!.toString()).toList();

    final orderBy = columns.contains('id') ? ' ORDER BY id DESC' : '';
    final rows = db.selectRows('SELECT * FROM "$quoted"$orderBy LIMIT ? OFFSET ?', [limit, offset]);

    return TablePage(columns: columns, rows: rows, totalRows: totalRows, offset: offset, limit: limit);
  }

  static int updateRow(
    PosDb db,
    String table,
    Map<String, Object?> values, {
    required String keyColumn,
    required Object? keyValue,
  }) {
    if (!_tableExists(db, table)) {
      throw ArgumentError('Unknown table: $table');
    }
    final quoted = _quoteIdent(table);
    final columns = values.keys.where((c) => c != keyColumn).toList();
    if (columns.isEmpty) return 0;
    final assignments = columns.map((c) => '"${_quoteIdent(c)}" = ?').join(', ');
    return db.executeWrite(
      'UPDATE "$quoted" SET $assignments WHERE "${_quoteIdent(keyColumn)}" = ?',
      [...columns.map((c) => values[c]), keyValue],
    );
  }

  static bool _tableExists(PosDb db, String table) {
    final rows = db.selectRows("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ?", [table]);
    return rows.isNotEmpty;
  }

  static String _quoteIdent(String name) => name.replaceAll('"', '""');
}
