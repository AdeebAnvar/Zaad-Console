import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:zaad_console/src/core/db/pos_db_locator.dart';

void main() {
  late Directory root;
  late Map<String, String> env;

  setUp(() {
    root = Directory.systemTemp.createTempSync('pos_db_locator_test_');
    env = {
      'USERPROFILE': p.join(root.path, 'user'),
      'LOCALAPPDATA': p.join(root.path, 'user', 'AppData', 'Local'),
      'APPDATA': p.join(root.path, 'user', 'AppData', 'Roaming'),
    };
  });

  tearDown(() => root.deleteSync(recursive: true));

  String makeDb(String parent, {int bytes = 4096}) {
    final file = File(p.join(parent, 'ZaadPOS', 'local', 'pos.sqlite'));
    file.createSync(recursive: true);
    file.writeAsBytesSync(List.filled(bytes, 0));
    return p.normalize(file.path);
  }

  void writePointer(String parent) {
    final pointer = File(p.join(env['LOCALAPPDATA']!, 'ZaadPOS', 'data_parent_path.txt'));
    pointer.createSync(recursive: true);
    pointer.writeAsStringSync('$parent\n');
  }

  List<DetectedPosDb> findWindows() => PosDbLocator.findAll(environment: env, operatingSystem: 'windows');

  test('finds the default Documents\\ZaadPOS database', () {
    final db = makeDb(p.join(env['USERPROFILE']!, 'Documents'));
    final found = findWindows();
    expect(found.map((d) => d.dbPath), [db]);
    expect(found.single.source, 'Documents');
    expect(found.single.zaadRoot, p.join(env['USERPROFILE']!, 'Documents', 'ZaadPOS'));
  });

  test('the POS pointer file wins even over a larger database elsewhere', () {
    final custom = p.join(root.path, 'D-drive', 'Data');
    final pointed = makeDb(custom, bytes: 1024);
    final documents = makeDb(p.join(env['USERPROFILE']!, 'Documents'), bytes: 8192);
    writePointer(custom);

    final found = findWindows();
    expect(found.map((d) => d.dbPath), [pointed, documents]);
    expect(found.first.source, 'POS data folder pointer');
  });

  test('without a pointer, the largest database comes first', () {
    final small = makeDb(p.join(env['USERPROFILE']!, 'Documents'), bytes: 1024);
    final large = makeDb(env['LOCALAPPDATA']!, bytes: 8192);
    final roaming = makeDb(p.join(env['APPDATA']!, 'Zaad', 'Zaad POS'), bytes: 2048);

    expect(findWindows().map((d) => d.dbPath), [large, roaming, small]);
  });

  test('ignores empty files and missing folders', () {
    makeDb(p.join(env['USERPROFILE']!, 'Documents'), bytes: 0);
    expect(findWindows(), isEmpty);
  });

  test('a pointer to the same folder as Documents is not listed twice', () {
    final documents = p.join(env['USERPROFILE']!, 'Documents');
    final db = makeDb(documents);
    writePointer(documents);

    final found = findWindows();
    expect(found.map((d) => d.dbPath), [db]);
    expect(found.single.source, 'POS data folder pointer');
  });

  test('a stale pointer to a missing folder falls back to the other locations', () {
    writePointer(p.join(root.path, 'gone'));
    final db = makeDb(p.join(env['USERPROFILE']!, 'Documents'));
    expect(findWindows().map((d) => d.dbPath), [db]);
  });

  test('linux looks in ~/Documents/ZaadPOS', () {
    final home = p.join(root.path, 'home');
    final db = makeDb(p.join(home, 'Documents'));
    final found = PosDbLocator.findAll(environment: {'HOME': home}, operatingSystem: 'linux');
    expect(found.map((d) => d.dbPath), [db]);
  });

  test('unsupported platforms return nothing', () {
    expect(PosDbLocator.findAll(environment: env, operatingSystem: 'ios'), isEmpty);
  });
}
