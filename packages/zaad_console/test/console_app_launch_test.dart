import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:zaad_console/zaad_console.dart';

class _NoPicker implements ConsoleFilePicker {
  @override
  Future<String?> pickDatabase({String? dialogTitle}) async => null;

  @override
  Future<String?> pickFolder({String? dialogTitle}) async => null;

  @override
  Future<String?> saveFile({
    required String fileName,
    required Uint8List bytes,
    String? dialogTitle,
    List<String>? allowedExtensions,
  }) async =>
      null;
}

void main() {
  late Directory temp;
  late String dbPath;
  late List<ConsoleLaunchRequest> configured;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('zaad_app_launch_');
    dbPath = p.join(temp.path, 'local', 'pos.sqlite');
    Directory(p.dirname(dbPath)).createSync(recursive: true);
    final db = sqlite3.open(dbPath);
    db.execute('''
      CREATE TABLE orders (
        id INTEGER PRIMARY KEY, invoice_number TEXT, status TEXT, created_at INTEGER
      );
      CREATE TABLE items (id INTEGER PRIMARY KEY, name TEXT, active INTEGER, category_id INTEGER);
      CREATE TABLE categories (id INTEGER PRIMARY KEY, name TEXT);
    ''');
    db.dispose();
    configured = [];
  });

  tearDown(() {
    try {
      temp.deleteSync(recursive: true);
    } on FileSystemException {
      // Windows may still hold a handle; leave it to the temp cleaner.
    }
  });

  Widget app({
    ConsoleLaunchRequest initial = const ConsoleLaunchRequest(),
    Stream<ConsoleLaunchRequest>? later,
  }) =>
      ConsoleApp(
        filePicker: _NoPicker(),
        initialLaunch: initial,
        launchRequests: later,
        configFor: (r) {
          configured.add(r);
          return ConsoleConfig(dbPath: r.dbPath!, deviceId: r.deviceId ?? 'fallback');
        },
      );

  /// The splash animates continuously, so frames are pumped for a fixed time
  /// instead of waiting to settle.
  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Launch validation does real file IO, which only completes when started
  /// outside the fake clock ([realAsync]). Splash timers then run on the real
  /// clock too, so tests that assert on the splash keep the fake clock.
  Future<void> pump(WidgetTester tester, Widget widget, {bool realAsync = true}) async {
    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    if (realAsync) {
      await tester.runAsync(() => tester.pumpWidget(widget));
    } else {
      await tester.pumpWidget(widget);
    }
    await settle(tester);
  }

  testWidgets('valid launch arguments open the database without the picker', (tester) async {
    await pump(tester, app(initial: ConsoleLaunchRequest.parse(['--db', dbPath, '--device-id', 'T1'])));

    expect(configured.single.deviceId, 'T1');
    expect(find.text('Health Summary'), findsOneWidget);
    expect(find.text('Pick pos.sqlite…'), findsNothing);
  });

  testWidgets('invalid launch arguments fall back to the picker with the reason', (tester) async {
    await pump(
      tester,
      app(initial: ConsoleLaunchRequest.parse(['--db', dbPath, '--mode', 'edit'])),
      realAsync: false,
    );

    expect(configured, isEmpty);
    expect(
      find.byWidgetPredicate((w) => w is SelectableText && (w.data ?? '').contains('Edit mode')),
      findsOneWidget,
    );
    expect(find.text('Pick pos.sqlite…'), findsOneWidget);
  });

  testWidgets('a forwarded launch replaces the open database', (tester) async {
    final later = StreamController<ConsoleLaunchRequest>();
    addTearDown(later.close);
    await pump(tester, app(later: later.stream));
    expect(configured, isEmpty);

    await tester.runAsync(() async {
      later.add(ConsoleLaunchRequest.parse(['--db', dbPath, '--device-id', 'T2']));
    });
    await settle(tester);

    expect(configured.single.deviceId, 'T2');
    expect(find.text('Health Summary'), findsOneWidget);
  });
}
