import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' show sqlite3;
import 'package:zaad_console/zaad_console.dart';

/// UI suite for the standalone Zaad Console.
/// Run: flutter test integration_test/doctor_ui_test.dart -d windows
/// Optional: --dart-define=ZAAD_DOCTOR_DB=<pos.sqlite from a POS UI run>
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const externalDb = String.fromEnvironment('ZAAD_DOCTOR_DB');

  late Directory tmp;
  late String healthyDb;
  late String brokenDb;

  setUpAll(() {
    tmp = Directory.systemTemp.createTempSync('zaad_console_ui_');
    healthyDb = _fixture(tmp.path, 'healthy', broken: false);
    brokenDb = _fixture(tmp.path, 'broken', broken: true);
  });
  tearDownAll(() {
    try {
      tmp.deleteSync(recursive: true);
    } on FileSystemException {
      // The last opened console may still hold the fixture; the OS temp folder is cleaned later.
    }
  });

  testWidgets('healthy SUB terminal: health, diagnostics all OK, order lookup', (t) async {
    final before = _digest(healthyDb);
    await _launch(t, healthyDb);

    await t.pumpUntil(find.text('Health Summary'), loadButton: 'Load health summary');
    expect(_infoValue(t, 'Role (MAIN/SUB)'), 'SUB');
    expect(_infoValue(t, 'Total orders'), '3');
    expect(_infoValue(t, 'Branch ID'), '1');

    await t.openSection(Icons.rule_folder_rounded);
    await t.pumpUntil(find.text('Stuck sync inbox (applied=0)'));
    expect(find.text('ISSUE'), findsNothing);
    expect(find.text('OK'), findsNWidgets(5));

    await t.openSection(Icons.receipt_long_rounded);
    await t.enterText(find.widgetWithText(TextField, 'Invoice number or order ID'), 'OLY-1-002');
    await t.tap(find.widgetWithText(FilledButton, 'Search'));
    await t.pumpUntil(find.text('OLY-1-002'));
    await t.tap(find.text('OLY-1-002').last);
    await t.pumpUntil(find.text('Order #2'));
    expect(_infoValue(t, 'server_order_id'), 'ORD-2');

    expect(_digest(healthyDb), _sameBytes(before), reason: 'console must never modify the POS database');
  });

  testWidgets('broken terminal: every fault class is flagged', (t) async {
    await _launch(t, brokenDb);
    await t.pumpUntil(find.text('Health Summary'), loadButton: 'Load health summary');
    await t.openSection(Icons.rule_folder_rounded);
    await t.pumpUntil(find.text('ISSUE'));
    expect(find.text('ISSUE'), findsNWidgets(5));
  });

  testWidgets('SQL shell runs reads and refuses writes', (t) async {
    final before = _digest(healthyDb);
    await _launch(t, healthyDb);
    await t.pumpUntil(find.text('Health Summary'), loadButton: 'Load health summary');
    await t.openSection(Icons.terminal_rounded);
    final input = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.hintText == 'SELECT * FROM orders LIMIT 10',
    );
    final run = find.text('Run');

    await t.typeInto(input, 'SELECT COUNT(*) AS n FROM orders');
    await t.tap(run);
    await t.pumpUntil(find.textContaining('1 row'));
    await t.tap(find.text('Clear output').first);
    await t.pump(const Duration(milliseconds: 300));

    await t.typeInto(input, 'DELETE FROM orders');
    await t.tap(run);
    await t.pumpUntil(find.textContaining('Write statements are blocked in read-only mode.'));

    expect(_digest(healthyDb), _sameBytes(before));
  });

  testWidgets('compare healthy vs broken terminal', (t) async {
    await _launch(t, healthyDb, picks: [brokenDb]);
    await t.pumpUntil(find.text('Health Summary'), loadButton: 'Load health summary');
    await t.openSection(Icons.compare_arrows_rounded);
    await t.pumpUntil(find.text('Database B'));
    expect(find.text('Open database'), findsOneWidget, reason: 'Database A defaults to the open database');
    // Last "pos.sqlite" is Database B's pick button.
    await t.tap(find.text('pos.sqlite').last);
    await t.pumpUntil(find.textContaining('broken'), reason: 'Database B shows the picked path');
    final run = find.text('Run compare');
    await t.pumpUntil(find.textContaining(RegExp('[Rr]un compare')));
    if (run.evaluate().isNotEmpty) await t.tap(run);
    await t.pumpUntil(find.text('Tables compared'), timeout: const Duration(seconds: 60));
    expect(find.text('items'), findsWidgets);
    expect(find.text('1 only B'), findsWidgets, reason: 'orphan item 999 exists only in the broken DB');
  });

  testWidgets('opens the database produced by the POS UI run', (t) async {
    await _launch(t, externalDb);
    await t.pumpUntil(find.text('Health Summary'), loadButton: 'Load health summary');
    expect(int.parse(_infoValue(t, 'Total orders')), greaterThan(0));
    await t.openSection(Icons.rule_folder_rounded);
    await t.pumpUntil(find.text('Duplicate server_order_id'));
  }, skip: externalDb.isEmpty);
}

/// Answers file dialogs from a queue of paths, like a user picking them in order.
class _FakePicker implements ConsoleFilePicker {
  _FakePicker(List<String> picks) : _queue = [...picks];
  final List<String> _queue;
  String? _next() => _queue.isEmpty ? null : _queue.removeAt(0);
  @override
  Future<String?> pickDatabase({String? dialogTitle}) async => _next();
  @override
  Future<String?> pickFolder({String? dialogTitle}) async {
    final next = _next();
    return next == null ? null : p.dirname(p.dirname(next));
  }
  @override
  Future<String?> saveFile({required String fileName, required Uint8List bytes, String? dialogTitle, List<String>? allowedExtensions}) async =>
      null;
}

Future<void> _launch(WidgetTester t, String dbPath, {List<String> picks = const []}) async {
  final picker = _FakePicker(picks);
  await t.pumpWidget(KeyedSubtree(
    key: UniqueKey(),
    child: ConsoleApp(
      filePicker: picker,
      initialLaunch: ConsoleLaunchRequest(dbPath: dbPath, deviceId: 'qa-ui'),
      configFor: (r) => ConsoleConfig(dbPath: r.dbPath!, deviceId: r.deviceId ?? 'qa-ui', filePicker: picker),
    ),
  ));
}

String _infoValue(WidgetTester t, String label) {
  final row = find.ancestor(of: find.text(label), matching: find.byType(Row)).first;
  final texts = find.descendant(of: row, matching: find.byType(Text)).evaluate().map((e) => (e.widget as Text).data ?? '');
  final selectable = find.descendant(of: row, matching: find.byType(SelectableText)).evaluate().map((e) => (e.widget as SelectableText).data ?? '');
  return [...texts, ...selectable].where((s) => s != label && s.isNotEmpty).first;
}

List<String> _visibleTexts() => [
      ...find.byType(RichText).evaluate().map((e) => (e.widget as RichText).text.toPlainText()),
      ...find.byType(EditableText).evaluate().map((e) => (e.widget as EditableText).controller.text),
    ].where((s) => s.trim().isNotEmpty).map((s) => s.replaceAll('\n', ' ')).take(80).toList();

Uint8List _digest(String path) => File(path).readAsBytesSync();

Matcher _sameBytes(Uint8List before) =>
    predicate<Uint8List>((after) => listEquals(after, before), 'unchanged file contents');

extension on WidgetTester {
  Future<void> pumpUntil(Finder f, {Duration timeout = const Duration(seconds: 30), String? loadButton, String? reason}) async {
    final end = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(end)) {
      await pump(const Duration(milliseconds: 100));
      if (f.evaluate().isNotEmpty) return;
      if (loadButton != null && find.text(loadButton).evaluate().isNotEmpty) {
        await tap(find.text(loadButton));
      }
    }
    final dump = File(p.join(Directory.systemTemp.path, 'zaad_console_ui_failure.txt'))
      ..writeAsStringSync(_visibleTexts().join('\n'));
    throw TestFailure('Timed out waiting for ${reason ?? f} (screen text dumped to ${dump.path})');
  }

  /// Types into a field the way a user does: focus it fresh, then type.
  Future<void> typeInto(Finder field, String text) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await pump(const Duration(milliseconds: 100));
    await tap(field);
    await pump(const Duration(milliseconds: 100));
    await enterText(field, text);
    await pump(const Duration(milliseconds: 100));
  }

  Future<void> openSection(IconData icon) async {
    await tap(find.descendant(of: find.byType(NavigationRail), matching: find.byIcon(icon)).first);
    await pump(const Duration(milliseconds: 300));
  }
}

/// Minimal ZaadPOS schema (Drift column names) with 3 orders; [broken] adds one
/// instance of each fault the Diagnostics screen checks.
String _fixture(String root, String name, {required bool broken}) {
  final zaad = Directory(p.join(root, name, 'ZaadPOS', 'local'))..createSync(recursive: true);
  File(p.join(root, name, 'ZaadPOS', 'shared_preferences.json')).writeAsStringSync('{"flutter.pos_local_role":"hub_sub"}');
  final path = p.join(zaad.path, 'pos.sqlite');
  final db = sqlite3.open(path);
  db.execute('''
    CREATE TABLE orders (id INTEGER PRIMARY KEY, invoice_number TEXT NOT NULL, created_at INTEGER, status TEXT,
      order_type TEXT, branch_id INTEGER, server_order_id TEXT, hub_metadata TEXT, hub_sync_pending INTEGER DEFAULT 0,
      pickup_token INTEGER, sale_push_uuid TEXT, total_amount REAL, discount_amount REAL, final_amount REAL,
      cash_amount REAL, credit_amount REAL, card_amount REAL, online_amount REAL);
    CREATE TABLE order_logs (id INTEGER PRIMARY KEY, order_json TEXT, created_at INTEGER, synced INTEGER);
    CREATE TABLE sync_inbox (id TEXT PRIMARY KEY, event_id TEXT, type TEXT, payload TEXT, raw_envelope TEXT, received_at INTEGER, applied INTEGER);
    CREATE TABLE sync_outbox (id TEXT PRIMARY KEY, event_type TEXT, payload TEXT, status TEXT, retry_count INTEGER, created_at INTEGER, next_retry_after INTEGER);
    CREATE TABLE categories (id INTEGER PRIMARY KEY, name TEXT);
    CREATE TABLE items (id INTEGER PRIMARY KEY, name TEXT, active INTEGER, category_id INTEGER);
    CREATE TABLE sessions (id INTEGER PRIMARY KEY, user_id INTEGER, branch_id INTEGER, role TEXT);
    INSERT INTO sessions VALUES (1, 11, 1, 'counter');
    INSERT INTO categories VALUES (1, 'Hot Drinks');
    INSERT INTO items VALUES (101, 'Tea', 1, 1);
  ''');
  final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  for (var i = 1; i <= 3; i++) {
    db.execute(
      "INSERT INTO orders VALUES (?, ?, ?, 'completed', 'take_away', 1, ?, '{}', 0, ?, ?, 5, 0, 5, 5, 0, 0, 0)",
      [i, 'OLY-1-00$i', now - i * 60, 'ORD-$i', i, 'ORD-$i'],
    );
  }
  if (broken) {
    db.execute(
      "INSERT INTO orders VALUES (4, '', ?, 'completed', 'take_away', 1, 'ORD-1', '{}', 0, NULL, NULL, 5, 0, 5, 5, 0, 0, 0)",
      [now],
    );
    db.execute("INSERT INTO sync_inbox VALUES ('i1', 'e1', 'ORDER_CREATE', '{}', '{}', ?, 0)", [now]);
    db.execute("INSERT INTO sync_outbox VALUES ('o1', 'ORDER_CREATE', '{}', 'PENDING', 0, ?, NULL)", [now]);
    db.execute("INSERT INTO items VALUES (999, 'Orphan', 1, 77)");
  }
  db.dispose();
  return path;
}
