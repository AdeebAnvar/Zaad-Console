import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:zaad_console/zaad_console.dart';

void main() {
  late Directory temp;
  late String dbPath;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('zaad_launch_');
    dbPath = p.join(temp.path, 'pos.sqlite');
    final db = sqlite3.open(dbPath);
    db.execute('CREATE TABLE orders (id INTEGER PRIMARY KEY)');
    db.dispose();
  });

  tearDown(() {
    try {
      temp.deleteSync(recursive: true);
    } on FileSystemException {
      // Windows may still hold a handle; leave it to the temp cleaner.
    }
  });

  Future<ConsoleLaunchRequest> validate(List<String> args) =>
      ConsoleLaunchValidator.validate(ConsoleLaunchRequest.parse(args));

  test('a real SQLite file passes', () async {
    final r = await validate(['--db', dbPath]);
    expect(r.canOpen, isTrue);
    expect(r.errors, isEmpty);
  });

  test('a missing file is rejected', () async {
    final r = await validate(['--db', p.join(temp.path, 'missing.sqlite')]);
    expect(r.canOpen, isFalse);
    expect(r.errors.single, contains('not found'));
  });

  test('a folder is rejected', () async {
    final r = await validate(['--db', temp.path]);
    expect(r.canOpen, isFalse);
    expect(r.errors.single, contains('not a folder'));
  });

  test('a non-SQLite file is rejected', () async {
    final fake = File(p.join(temp.path, 'fake.sqlite'))..writeAsStringSync('hello, not a database');
    final r = await validate(['--db', fake.path]);
    expect(r.canOpen, isFalse);
    expect(r.errors.single, contains('Not a SQLite database'));
  });

  test('an empty file is rejected', () async {
    final empty = File(p.join(temp.path, 'empty.sqlite'))..createSync();
    expect((await validate(['--db', empty.path])).canOpen, isFalse);
  });

  test('missing logs/backups folders are dropped with a warning', () async {
    final r = await validate([
      '--db', dbPath,
      '--logs', p.join(temp.path, 'no-logs'),
      '--backups', p.join(temp.path, 'no-backups'),
    ]);
    expect(r.canOpen, isTrue);
    expect(r.logsDir, isNull);
    expect(r.backupsDir, isNull);
    expect(r.warnings, hasLength(2));
  });

  test('existing logs/backups folders are kept', () async {
    final logs = Directory(p.join(temp.path, 'logs'))..createSync();
    final backups = Directory(p.join(temp.path, 'backup'))..createSync();
    final r = await validate(['--db', dbPath, '--logs', logs.path, '--backups', backups.path]);
    expect(r.warnings, isEmpty);
    expect(r.logsDir, p.normalize(logs.path));
    expect(r.backupsDir, p.normalize(backups.path));
  });

  test('parse errors are passed through without touching the disk', () async {
    final r = await validate(['--db', dbPath, '--mode', 'edit']);
    expect(r.canOpen, isFalse);
    expect(r.errors.single, contains('Edit mode'));
  });
}
