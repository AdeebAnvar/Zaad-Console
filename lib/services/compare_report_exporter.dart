import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

import '../db/diagnostic_queries.dart';
import '../db/table_compare.dart';

enum CompareReportFormat { json, txt }

abstract final class CompareReportExporter {
  static String buildReport({
    required CompareResult result,
    required TableCompareOptions options,
    CompareReportFormat format = CompareReportFormat.txt,
  }) {
    return format == CompareReportFormat.json
        ? _toJson(result, options)
        : _toText(result, options);
  }

  static Future<String?> export({
    required CompareResult result,
    required TableCompareOptions options,
    CompareReportFormat format = CompareReportFormat.json,
  }) async {
    final ext = format == CompareReportFormat.json ? 'json' : 'txt';
    final content = buildReport(result: result, options: options, format: format);

    final path = await FilePicker.platform.saveFile(
      dialogTitle: 'Export compare report',
      fileName: 'compare_report.$ext',
      type: FileType.custom,
      allowedExtensions: [ext],
      bytes: Uint8List.fromList(utf8.encode(content)),
    );
    return path;
  }

  static String _toJson(CompareResult result, TableCompareOptions options) {
    final tables = <Map<String, dynamic>>[];
    for (final s in result.tables) {
      tables.add({
        'table': s.tableName,
        'key_column': s.keyColumn,
        'left_count': s.leftCount,
        'right_count': s.rightCount,
        'matched': s.matchedKeys.toList()..sort(),
        'only_a': s.onlyInLeft,
        'only_b': s.onlyInRight,
        'matched_with_column_diffs': s.matchedWithDiffs.toList()..sort(),
      });
    }

    final payload = {
      'generated_at': DateTime.now().toIso8601String(),
      'left_label': result.leftLabel,
      'right_label': result.rightLabel,
      'match_scope': options.scope.name,
      'custom_column': options.customColumn,
      'summary': {
        'left_order_count': result.leftOrderCount,
        'right_order_count': result.rightOrderCount,
        'left_active_items': result.leftActiveItems,
        'right_active_items': result.rightActiveItems,
        'tables_compared': result.tables.length,
        'server_order_id_collisions': result.collidingServerOrderIds.length,
      },
      'tables': tables,
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  static String _toText(CompareResult result, TableCompareOptions options) {
    final buf = StringBuffer()
      ..writeln('ZaadPOS Compare Report')
      ..writeln('Generated: ${DateTime.now().toIso8601String()}')
      ..writeln('A: ${result.leftLabel}')
      ..writeln('B: ${result.rightLabel}')
      ..writeln('Match scope: ${options.scope.label}');
    if (options.customColumn != null) {
      buf.writeln('Custom column: ${options.customColumn}');
    }
    buf
      ..writeln('=== Summary ===')
      ..writeln('Orders: ${result.leftOrderCount} vs ${result.rightOrderCount}')
      ..writeln('Active items: ${result.leftActiveItems} vs ${result.rightActiveItems}')
      ..writeln('Tables compared: ${result.tables.length}')
      ..writeln('server_order_id collisions: ${result.collidingServerOrderIds.length}')
      ..writeln();

    for (final s in result.tables) {
      buf
        ..writeln('--- ${s.tableName} (key: ${s.keyColumn ?? "none"}) ---')
        ..writeln('  A rows: ${s.leftCount}  B rows: ${s.rightCount}')
        ..writeln('  Matched (${s.matchCount}): ${s.matchedKeys.take(50).join(", ")}${s.matchCount > 50 ? "…" : ""}')
        ..writeln('  Only A (${s.onlyInLeft.length}): ${s.onlyInLeft.take(50).join(", ")}${s.onlyInLeft.length > 50 ? "…" : ""}')
        ..writeln('  Only B (${s.onlyInRight.length}): ${s.onlyInRight.take(50).join(", ")}${s.onlyInRight.length > 50 ? "…" : ""}');
      if (s.matchedWithDiffs.isNotEmpty) {
        buf.writeln(
          '  Matched with diffs (${s.diffCount}): ${s.matchedWithDiffs.take(30).join(", ")}${s.diffCount > 30 ? "…" : ""}',
        );
      }
      buf.writeln();
    }

    return buf.toString();
  }
}
