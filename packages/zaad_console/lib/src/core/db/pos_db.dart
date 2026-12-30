import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../sql/sql_runner.dart';
import 'diagnostic_queries.dart';
import 'table_browser.dart';
import 'zaad_tables.dart';

/// Opens [pos.sqlite]. Default is read-only. WAL sidecars are read for a
/// consistent snapshot. Write mode is used only after support unlock.
class PosDb {
  PosDb._(
    this._db,
    this.filePath,
    this.zaadFolderPath,
    this.backupFolderPath, {
    required this.readOnly,
  });

  final Database _db;
  final String filePath;
  final String? zaadFolderPath;

  /// The POS's backup folder, scanned read-only.
  final String? backupFolderPath;

  final bool readOnly;

  bool _closed = false;
  final Map<String, Set<String>> _columnCache = {};

  static PosDbOpenResult open({
    required String dbPath,
    String? zaadFolderPath,
    String? backupFolderPath,
    bool readOnly = true,
  }) {
    final normalized = p.normalize(dbPath);
    final file = File(normalized);
    if (!file.existsSync()) {
      return PosDbOpenResult.failure('Database file not found:\n$normalized');
    }

    final openAttempt = readOnly ? _openReadOnly(normalized) : _openWritable(normalized);
    if (openAttempt.error != null) {
      return PosDbOpenResult.failure(openAttempt.error!);
    }

    final db = openAttempt.db!;
    try {
      if (readOnly) {
        try {
          db.execute('PRAGMA query_only = ON');
        } catch (_) {
          // Some SQLite builds reject query_only on a read-only handle — safe to skip.
        }
      } else {
        db.execute('PRAGMA busy_timeout = 5000');
      }
      db.select('SELECT 1');

      if (!_hasTable(db, ZaadTables.orders)) {
        db.dispose();
        return PosDbOpenResult.failure(
          'File is not a ZaadPOS database (missing orders table):\n$normalized',
        );
      }

      return PosDbOpenResult.success(
        PosDb._(
          db,
          normalized,
          zaadFolderPath,
          backupFolderPath,
          readOnly: readOnly,
        ),
      );
    } catch (e) {
      db.dispose();
      return PosDbOpenResult.failure(_openErrorMessage(normalized, e));
    }
  }

  static ({Database? db, String? error}) _openWritable(String path) {
    try {
      final db = sqlite3.open(path, mode: OpenMode.readWrite);
      db.select('SELECT 1');
      return (db: db, error: null);
    } catch (e) {
      return (db: null, error: _openErrorMessage(path, e));
    }
  }

  /// Tries several read-only open strategies (plain path, URI mode=ro, immutable).
  static ({Database? db, String? error}) _openReadOnly(String path) {
    final attempts = <String Function()>[
      () => path,
      () => Uri.file(path, windows: Platform.isWindows).toString(),
      () {
        final uri = Uri(
          scheme: 'file',
          path: p.toUri(path).path,
          queryParameters: const {'mode': 'ro'},
        );
        return uri.toString();
      },
      () {
        final uri = Uri(
          scheme: 'file',
          path: p.toUri(path).path,
          queryParameters: const {'mode': 'ro', 'immutable': '1'},
        );
        return uri.toString();
      },
      () {
        final uri = Uri(
          scheme: 'file',
          path: p.toUri(path).path,
          queryParameters: const {'mode': 'ro', 'nolock': '1'},
        );
        return uri.toString();
      },
    ];

    Object? lastError;
    for (var i = 0; i < attempts.length; i++) {
      final target = attempts[i]();
      final useUri = i > 0;
      try {
        final db = sqlite3.open(
          target,
          mode: OpenMode.readOnly,
          uri: useUri,
        );
        db.select('SELECT 1');
        return (db: db, error: null);
      } catch (e) {
        lastError = e;
      }
    }

    return (db: null, error: _openErrorMessage(path, lastError ?? 'unknown error'));
  }

  static String _openErrorMessage(String path, Object error) {
    final text = error.toString().toLowerCase();
    if (text.contains('locked') || text.contains('busy')) {
      return 'Database is locked — close ZaadPOS on this device and try again.\n$path';
    }
    if (text.contains('unable to open') || text.contains('cantopen')) {
      final wal = File('$path-wal').existsSync();
      final shm = File('$path-shm').existsSync();
      return 'Could not open database (SQLite error 14 — access denied or path issue).\n'
          '$path\n\n'
          'Try:\n'
          '• Close ZaadPOS if it is running on this device\n'
          '• Use a local copy of pos.sqlite (not cloud-synced paths)\n'
          '• Ensure read permission on pos.sqlite'
          '${wal || shm ? ' and its -wal/-shm sidecars' : ''}\n\n'
          '$error';
    }
    if (text.contains('not a database') || text.contains('malformed')) {
      return 'Not a valid SQLite database:\n$path\n\n$error';
    }
    return 'Could not open database:\n$path\n\n$error';
  }

  static bool _hasTable(Database db, String name) {
    final rows = db.select(
      "SELECT name FROM sqlite_master WHERE type='table' AND name=?",
      [name],
    );
    return rows.isNotEmpty;
  }

  bool tableExists(String name) => _hasTable(_db, name);

  bool hasColumn(String table, String column) {
    final cached = _columnCache[table];
    if (cached != null) return cached.contains(column);

    if (!tableExists(table)) {
      _columnCache[table] = {};
      return false;
    }

    final rows = _db.select("PRAGMA table_info('$table')");
    final names = rows.map((r) => r['name'].toString()).toSet();
    _columnCache[table] = names;
    return names.contains(column);
  }

  int? scalarInt(String sql, [List<Object?> args = const []]) {
    final rows = _db.select(sql, args);
    if (rows.isEmpty) return null;
    final value = rows.first.values.first;
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString());
  }

  String? scalarString(String sql, [List<Object?> args = const []]) {
    final rows = _db.select(sql, args);
    if (rows.isEmpty) return null;
    final value = rows.first.values.first;
    return value?.toString();
  }

  List<Map<String, Object?>> selectRows(String sql, [List<Object?> args = const []]) {
    return _db.select(sql, args).map((r) => Map<String, Object?>.from(r)).toList();
  }

  /// Runs a write statement. Throws if this handle is read-only.
  int executeWrite(String sql, [List<Object?> args = const []]) {
    if (readOnly) {
      throw StateError('Database is open read-only.');
    }
    _db.execute(sql, args);
    _columnCache.clear();
    return _db.updatedRows;
  }

  Future<HealthSummary> loadHealthSummary() async => DiagnosticQueries.health(this);

  Future<List<DiagnosticCheck>> loadDiagnosticChecks() async =>
      DiagnosticQueries.runAll(this);

  Future<List<Map<String, Object?>>> listAllOrders({int limit = 500}) =>
      Future.value(DiagnosticQueries.listAllOrders(this, limit: limit));

  Future<List<Map<String, Object?>>> searchOrders(String query) =>
      Future.value(DiagnosticQueries.searchOrders(this, query));

  Future<Map<String, Object?>?> orderDetail(int orderId) async =>
      DiagnosticQueries.orderDetail(this, orderId);

  Future<CompareResult> compareWith(PosDb other) async =>
      DiagnosticQueries.compare(this, other);

  Future<List<TableSummary>> listTables() async => TableBrowser.listTables(this);

  Future<TablePage> loadTablePage(String table, {int limit = 100, int offset = 0}) async =>
      TableBrowser.loadPage(this, table, limit: limit, offset: offset);

  Future<SqlRunResult> runSql(
    String sql, {
    int limit = SqlRunner.defaultLimit,
    bool allowWrite = false,
  }) async =>
      SqlRunner.run(this, sql, limit: limit, allowWrite: allowWrite && !readOnly);

  int get fileSizeBytes => File(filePath).lengthSync();

  bool get hasWalSidecar => File('$filePath-wal').existsSync();

  void close() {
    if (_closed) return;
    _closed = true;
    _db.dispose();
  }
}

class PosDbOpenResult {
  const PosDbOpenResult._({this.db, this.error});

  final PosDb? db;
  final String? error;

  bool get ok => db != null;

  factory PosDbOpenResult.success(PosDb db) => PosDbOpenResult._(db: db);

  factory PosDbOpenResult.failure(String error) => PosDbOpenResult._(error: error);
}
