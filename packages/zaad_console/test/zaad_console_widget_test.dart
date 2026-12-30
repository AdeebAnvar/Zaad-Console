import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:zaad_console/zaad_console.dart';

void main() {
  late Directory tempDir;
  late String dbPath;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('zaad_console_widget_');
    dbPath = p.join(tempDir.path, 'local', 'pos.sqlite');
    Directory(p.dirname(dbPath)).createSync(recursive: true);
    final db = sqlite3.open(dbPath);
    db.execute('''
      CREATE TABLE orders (
        id INTEGER PRIMARY KEY, invoice_number TEXT, status TEXT, created_at INTEGER
      );
      INSERT INTO orders VALUES (1, 'INV-001', 'paid', 1700000000), (2, 'INV-002', 'paid', 1700000100);
      CREATE TABLE items (id INTEGER PRIMARY KEY, name TEXT, active INTEGER, category_id INTEGER);
      CREATE TABLE categories (id INTEGER PRIMARY KEY, name TEXT);
    ''');
    db.dispose();
  });

  tearDown(() {
    // Windows can hold the handle briefly after the widget tree is torn down.
    try {
      tempDir.deleteSync(recursive: true);
    } on FileSystemException {
      // Leave it for the OS temp cleaner.
    }
  });

  Future<void> pumpConsole(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: ZaadConsole(config: ConsoleConfig(dbPath: dbPath, deviceId: 'test-device')),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('opens the configured database straight into Health', (tester) async {
    await pumpConsole(tester);
    expect(find.text('Health Summary'), findsOneWidget);
  });

  testWidgets('Orders search survives switching to another section and back', (tester) async {
    await pumpConsole(tester);

    await tester.tap(find.byIcon(Icons.receipt_long_rounded));
    await tester.pumpAndSettle();
    expect(find.text('INV-001'), findsOneWidget);
    expect(find.text('INV-002'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'INV-002');
    await tester.tap(find.widgetWithText(FilledButton, 'Search'));
    await tester.pumpAndSettle();
    expect(find.text('INV-001'), findsNothing);

    await tester.tap(find.byIcon(Icons.table_chart_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.receipt_long_rounded));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(TextField, 'INV-002'), findsOneWidget);
    expect(find.text('INV-001'), findsNothing);
    expect(find.text('INV-002'), findsNWidgets(2));
  });

  testWidgets('Tables page searches the grid and opens a table', (tester) async {
    await pumpConsole(tester);

    await tester.tap(find.byIcon(Icons.table_chart_outlined));
    await tester.pumpAndSettle();

    expect(find.text('Search tables…'), findsOneWidget);
    expect(find.text('orders'), findsWidgets);
    expect(find.text('items'), findsWidgets);
    expect(find.text('categories'), findsWidgets);

    await tester.enterText(find.byType(TextField), 'ord');
    await tester.pumpAndSettle();

    expect(find.text('orders'), findsWidgets);
    expect(find.text('items'), findsNothing);
    expect(find.text('1 of 3 tables'), findsOneWidget);

    await tester.tap(find.text('orders').first);
    await tester.pumpAndSettle();
    expect(find.text('INV-001'), findsOneWidget);
  });

  testWidgets('embedded mode hides file pickers', (tester) async {
    await pumpConsole(tester);

    await tester.tap(find.byIcon(Icons.folder_open_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Open pos.sqlite'), findsNothing);
    expect(find.text('Resolved paths'), findsOneWidget);
  });
}
