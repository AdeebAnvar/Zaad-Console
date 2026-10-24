import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:zaad_console/src/core/db/pos_db.dart';
import 'package:zaad_console/src/core/db/schema_helpers.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  late Directory tempDir;
  final opened = <PosDb>[];

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('schema_helper_test_');
  });

  tearDown(() {
    for (final db in opened) {
      db.close();
    }
    opened.clear();
    tempDir.deleteSync(recursive: true);
  });

  PosDb openFixture(List<String> statements, {String name = 'pos.sqlite'}) {
    final path = p.join(tempDir.path, name);
    final writer = sqlite3.open(path);
    try {
      for (final sql in statements) {
        writer.execute(sql);
      }
    } finally {
      writer.dispose();
    }
    final result = PosDb.open(dbPath: path);
    expect(result.ok, isTrue, reason: result.error);
    opened.add(result.db!);
    return result.db!;
  }

  const ordersTable = 'CREATE TABLE orders (id INTEGER PRIMARY KEY, invoice_number TEXT)';

  group('modern schema (items.active present)', () {
    late PosDb db;

    setUp(() {
      db = openFixture([
        ordersTable,
        'CREATE TABLE items (id INTEGER PRIMARY KEY, name TEXT, active INTEGER, category_id INTEGER)',
        "INSERT INTO items VALUES (1, 'a', 1, 1), (2, 'b', 0, 1), (3, 'c', 1, 2)",
      ]);
    });

    test('countCatalogItems counts only active rows', () {
      expect(SchemaHelper.countCatalogItems(db), 2);
    });

    test('activeItemIds returns only active ids', () {
      expect(SchemaHelper.activeItemIds(db), {1, 3});
    });

    test('catalogItemsNote is null', () {
      expect(SchemaHelper.catalogItemsNote(db), isNull);
    });

    test('itemsWhereClause applies the active filter with optional alias', () {
      expect(SchemaHelper.itemsWhereClause(db), 'WHERE active = 1');
      expect(SchemaHelper.itemsWhereClause(db, tableAlias: 'i'), 'WHERE i.active = 1');
    });

    test('itemsAndClause combines the active filter with the condition', () {
      expect(
        SchemaHelper.itemsAndClause(db, 'c.id IS NULL'),
        'WHERE i.active = 1 AND c.id IS NULL',
      );
    });
  });

  group('legacy schema (items.active missing)', () {
    late PosDb db;

    setUp(() {
      db = openFixture([
        ordersTable,
        'CREATE TABLE items (id INTEGER PRIMARY KEY, name TEXT, category_id INTEGER)',
        "INSERT INTO items VALUES (1, 'a', 1), (2, 'b', 1), (3, 'c', 2)",
      ]);
    });

    test('countCatalogItems counts every row', () {
      expect(SchemaHelper.countCatalogItems(db), 3);
    });

    test('activeItemIds returns every id', () {
      expect(SchemaHelper.activeItemIds(db), {1, 2, 3});
    });

    test('catalogItemsNote explains the legacy fallback', () {
      expect(SchemaHelper.catalogItemsNote(db), contains('items.active'));
    });

    test('itemsWhereClause is empty', () {
      expect(SchemaHelper.itemsWhereClause(db), isEmpty);
    });

    test('itemsAndClause uses only the condition', () {
      expect(SchemaHelper.itemsAndClause(db, 'c.id IS NULL'), 'WHERE c.id IS NULL');
    });
  });

  group('items table missing', () {
    late PosDb db;

    setUp(() {
      db = openFixture([ordersTable]);
    });

    test('counts and ids are empty', () {
      expect(SchemaHelper.countCatalogItems(db), 0);
      expect(SchemaHelper.activeItemIds(db), isEmpty);
    });

    test('catalogItemsNote is null', () {
      expect(SchemaHelper.catalogItemsNote(db), isNull);
    });
  });

  group('scalarIfColumn', () {
    late PosDb db;

    setUp(() {
      db = openFixture([
        'CREATE TABLE orders (id INTEGER PRIMARY KEY, invoice_number TEXT, hub_sync_pending INTEGER)',
        "INSERT INTO orders VALUES (1, 'A1', 1), (2, 'A2', 0), (3, 'A3', 1)",
      ]);
    });

    test('runs the query when the column exists', () {
      expect(
        SchemaHelper.scalarIfColumn(
          db,
          'orders',
          'hub_sync_pending',
          'SELECT COUNT(*) FROM orders WHERE hub_sync_pending = 1',
        ),
        2,
      );
    });

    test('returns null without querying when the column is missing', () {
      expect(
        SchemaHelper.scalarIfColumn(db, 'orders', 'server_order_id', 'SELECT no_such_column FROM orders'),
        isNull,
      );
    });

    test('returns null when the table is missing', () {
      expect(
        SchemaHelper.scalarIfColumn(db, 'sessions', 'role', 'SELECT role FROM sessions'),
        isNull,
      );
    });
  });

  group('read-only guarantees of the fixture handle', () {
    test('PosDb rejects files without an orders table', () {
      final path = p.join(tempDir.path, 'not_pos.sqlite');
      final writer = sqlite3.open(path);
      writer.execute('CREATE TABLE something (id INTEGER)');
      writer.dispose();

      final result = PosDb.open(dbPath: path);
      expect(result.ok, isFalse);
      expect(result.error, contains('missing orders table'));
    });

    test('writes through the PosDb handle fail', () {
      final db = openFixture([ordersTable]);
      expect(
        () => db.selectRows("INSERT INTO orders (invoice_number) VALUES ('X') RETURNING id"),
        throwsA(isA<SqliteException>()),
      );
    });
  });
}
