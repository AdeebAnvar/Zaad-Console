import '../db/pos_db.dart';

class SqlRunResult {
  const SqlRunResult({
    required this.sql,
    required this.durationMs,
    this.columns = const [],
    this.rows = const [],
    this.message,
    this.error,
  });

  final String sql;
  final int durationMs;
  final List<String> columns;
  final List<Map<String, Object?>> rows;
  final String? message;
  final String? error;

  bool get ok => error == null;
}

abstract final class SqlRunner {
  static const defaultLimit = 200;
  static const maxLimit = 1000;

  static final _allowedStart = RegExp(
    r'^\s*(SELECT|WITH|PRAGMA|EXPLAIN)\b',
    caseSensitive: false,
    dotAll: true,
  );

  static final _writeStart = RegExp(
    r'^\s*(INSERT|UPDATE|DELETE|DROP|ALTER|CREATE|REPLACE|ATTACH|DETACH|REINDEX|VACUUM)\b',
    caseSensitive: false,
    dotAll: true,
  );

  static final _allowedWrite = RegExp(
    r'^\s*(INSERT|UPDATE|DELETE|REPLACE)\b',
    caseSensitive: false,
    dotAll: true,
  );

  static final _unsafePragma = RegExp(
    r'^\s*PRAGMA\s+(?!table_info|index_list|index_info|foreign_key_list|'
    r'database_list|compile_options|journal_mode|encoding|user_version|'
    r'page_count|freelist_count|schema_version)\b',
    caseSensitive: false,
    dotAll: true,
  );

  static SqlRunResult run(
    PosDb db,
    String input, {
    int limit = defaultLimit,
    bool allowWrite = false,
  }) {
    final sql = _normalize(input);
    if (sql.isEmpty) {
      return SqlRunResult(sql: '', durationMs: 0, error: 'Enter a SQL statement.');
    }

    final statements = _splitStatements(sql);
    if (statements.isEmpty) {
      return SqlRunResult(sql: '', durationMs: 0, error: 'Enter a SQL statement.');
    }

    if (statements.length > 1) {
      return SqlRunResult(
        sql: sql,
        durationMs: 0,
        error: 'Run one statement at a time (remove extra semicolons).',
      );
    }

    final statement = statements.single;

    final isWrite = _writeStart.hasMatch(statement);
    if (isWrite && !allowWrite) {
      return SqlRunResult(
        sql: statement,
        durationMs: 0,
        error: 'Write statements are blocked in read-only mode.',
      );
    }

    if (isWrite && allowWrite && !_allowedWrite.hasMatch(statement)) {
      return SqlRunResult(
        sql: statement,
        durationMs: 0,
        error: 'Only INSERT, UPDATE, DELETE and REPLACE are allowed in edit mode.',
      );
    }

    if (!isWrite && !_allowedStart.hasMatch(statement)) {
      return SqlRunResult(
        sql: statement,
        durationMs: 0,
        error: allowWrite
            ? 'Only SELECT, WITH, PRAGMA, EXPLAIN, INSERT, UPDATE and DELETE are allowed.'
            : 'Only read-only queries are allowed (SELECT, WITH, PRAGMA, EXPLAIN).',
      );
    }

    if (!isWrite && _unsafePragma.hasMatch(statement)) {
      return SqlRunResult(
        sql: statement,
        durationMs: 0,
        error: 'This PRAGMA is blocked in read-only mode.',
      );
    }

    if (isWrite) {
      final started = DateTime.now();
      try {
        final changed = db.executeWrite(statement);
        final elapsed = DateTime.now().difference(started).inMilliseconds;
        return SqlRunResult(
          sql: statement,
          durationMs: elapsed,
          message: '$changed row${changed == 1 ? '' : 's'} changed (${elapsed}ms)',
        );
      } catch (e) {
        final elapsed = DateTime.now().difference(started).inMilliseconds;
        return SqlRunResult(sql: statement, durationMs: elapsed, error: e.toString());
      }
    }

    final capped = _capLimit(statement, limit.clamp(1, maxLimit));
    final started = DateTime.now();

    try {
      final rows = db.selectRows(capped);
      final elapsed = DateTime.now().difference(started).inMilliseconds;

      if (rows.isEmpty) {
        return SqlRunResult(
          sql: capped,
          durationMs: elapsed,
          message: 'Query returned 0 rows.',
        );
      }

      final columns = rows.first.keys.toList();
      return SqlRunResult(
        sql: capped,
        durationMs: elapsed,
        columns: columns,
        rows: rows,
        message: '${rows.length} row${rows.length == 1 ? '' : 's'} (${elapsed}ms)',
      );
    } catch (e) {
      final elapsed = DateTime.now().difference(started).inMilliseconds;
      return SqlRunResult(sql: capped, durationMs: elapsed, error: e.toString());
    }
  }

  static String _normalize(String input) {
    final lines = input.split('\n');
    final kept = <String>[];
    for (final line in lines) {
      final trimmed = line.trimLeft();
      if (trimmed.startsWith('--')) continue;
      kept.add(line);
    }
    return kept.join('\n').trim();
  }

  static List<String> _splitStatements(String sql) {
    final parts = sql.split(';').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    return parts;
  }

  static String _capLimit(String sql, int limit) {
    final upper = sql.toUpperCase();
    if (!upper.contains('SELECT')) return sql;
    if (RegExp(r'\bLIMIT\b', caseSensitive: false).hasMatch(sql)) return sql;
    final trimmed = sql.trimRight();
    return '$trimmed LIMIT $limit';
  }
}

/// Formats SQL run results for clipboard export.
abstract final class SqlResultFormatter {
  static String toTsv(SqlRunResult result) {
    if (result.error != null) return result.error!;
    if (result.columns.isEmpty) return result.message ?? '';

    final buf = StringBuffer()
      ..writeln(result.columns.map(_escapeTsvCell).join('\t'));
    for (final row in result.rows) {
      buf.writeln(result.columns.map((c) => _escapeTsvCell(row[c])).join('\t'));
    }
    return buf.toString().trimRight();
  }

  static String toOutputBlock(String sql, SqlRunResult result) {
    final buf = StringBuffer('> $sql\n\n');
    if (result.error != null) {
      buf.write(result.error);
    } else if (result.columns.isNotEmpty) {
      buf.write(toTsv(result));
      if (result.message != null) {
        buf.write('\n\n${result.message}');
      }
    } else {
      buf.write(result.message ?? 'OK');
    }
    return buf.toString();
  }

  static String _escapeTsvCell(Object? value) {
    final text = value == null ? 'NULL' : value.toString();
    if (text.contains('\t') || text.contains('\n') || text.contains('"')) {
      return '"${text.replaceAll('"', '""')}"';
    }
    return text;
  }
}
