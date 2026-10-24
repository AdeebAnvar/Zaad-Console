import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:zaad_console/zaad_console.dart';

void main() {
  final root = Platform.isWindows ? r'C:\ZaadPOS' : '/srv/ZaadPOS';
  final db = p.join(root, 'local', 'pos.sqlite');
  final logs = p.join(root, 'logs');
  final backups = p.join(root, 'backup');

  group('parse', () {
    test('no arguments is an empty request (show the picker)', () {
      final r = ConsoleLaunchRequest.parse(const []);
      expect(r.isEmpty, isTrue);
      expect(r.canOpen, isFalse);
      expect(r.errors, isEmpty);
    });

    test('reads every supported flag', () {
      final r = ConsoleLaunchRequest.parse([
        '--db', db,
        '--device-id', 'TERM-01',
        '--logs', logs,
        '--backups', backups,
        '--tenant', 'shop.42',
        '--mode', 'readonly',
      ]);
      expect(r.errors, isEmpty);
      expect(r.warnings, isEmpty);
      expect(r.canOpen, isTrue);
      expect(r.dbPath, db);
      expect(r.deviceId, 'TERM-01');
      expect(r.logsDir, logs);
      expect(r.backupsDir, backups);
      expect(r.tenantId, 'shop.42');
    });

    test('accepts --flag=value and paths containing spaces', () {
      final spaced = p.join(root, 'My Shop', 'pos.sqlite');
      final r = ConsoleLaunchRequest.parse(['--db=$spaced', '--DEVICE-ID=a1']);
      expect(r.errors, isEmpty);
      expect(r.dbPath, spaced);
      expect(r.deviceId, 'a1');
    });

    test('normalizes paths', () {
      final messy = p.join(root, 'local', '..', 'local', 'pos.sqlite');
      expect(ConsoleLaunchRequest.parse(['--db', messy]).dbPath, db);
    });

    test('--mode edit is refused', () {
      final r = ConsoleLaunchRequest.parse(['--db', db, '--mode', 'edit']);
      expect(r.canOpen, isFalse);
      expect(r.errors.single, contains('Edit mode'));
    });

    test('--mode with any other value is refused', () {
      final r = ConsoleLaunchRequest.parse(['--db', db, '--mode=write']);
      expect(r.canOpen, isFalse);
      expect(r.errors.single, contains('Unknown --mode'));
    });

    test('--mode is case-insensitive for readonly', () {
      expect(ConsoleLaunchRequest.parse(['--db', db, '--mode', 'ReadOnly']).canOpen, isTrue);
    });

    test('a flag without a value is an error', () {
      final r = ConsoleLaunchRequest.parse(['--db', '--device-id', 'x']);
      expect(r.canOpen, isFalse);
      expect(r.errors, contains('--db needs a value.'));
    });

    test('a repeated flag is an error rather than a guess', () {
      final r = ConsoleLaunchRequest.parse(['--db', db, '--db', p.join(root, 'other.sqlite')]);
      expect(r.canOpen, isFalse);
      expect(r.errors.single, contains('more than once'));
    });

    test('relative paths are refused', () {
      final r = ConsoleLaunchRequest.parse(['--db', 'pos.sqlite']);
      expect(r.canOpen, isFalse);
      expect(r.errors.single, contains('absolute path'));
    });

    test('other flags without --db are an error', () {
      final r = ConsoleLaunchRequest.parse(['--device-id', 'TERM-01']);
      expect(r.isEmpty, isFalse);
      expect(r.canOpen, isFalse);
      expect(r.errors.single, contains('--db is required'));
    });

    test('ids with delimiters or whitespace are refused', () {
      for (final bad in ['a|b', 'has space', '-leading', 'x' * 129]) {
        final r = ConsoleLaunchRequest.parse(['--db', db, '--device-id', bad]);
        expect(r.canOpen, isFalse, reason: bad);
      }
      final tenant = ConsoleLaunchRequest.parse(['--db', db, '--tenant', 'a|b']);
      expect(tenant.canOpen, isFalse);
    });

    test('unknown flags and stray values are ignored with a warning', () {
      final r = ConsoleLaunchRequest.parse(['--db', db, '--verbose', 'stray', '--color=auto']);
      expect(r.canOpen, isTrue);
      expect(r.warnings, hasLength(2));
      expect(r.warnings.first, contains('--verbose'));
    });

    test('Cocoa debug arguments are skipped silently', () {
      final r = ConsoleLaunchRequest.parse(['-NSDocumentRevisionsDebugMode', 'YES', '--db', db]);
      expect(r.canOpen, isTrue);
      expect(r.warnings, isEmpty);
    });
  });

  group('parseUri', () {
    test('reads the same keys as the flags', () {
      final uri = Uri(scheme: 'zaadconsole', host: 'open', queryParameters: {
        'db': db,
        'device-id': 'TERM-01',
        'backups': backups,
        'mode': 'readonly',
      });
      final r = ConsoleLaunchRequest.parseUri(uri);
      expect(r.errors, isEmpty);
      expect(r.dbPath, db);
      expect(r.deviceId, 'TERM-01');
      expect(r.backupsDir, backups);
    });

    test('a URL passed as an argument is parsed as a URL', () {
      final url = Uri(scheme: 'zaadconsole', host: 'open', queryParameters: {'db': db}).toString();
      final r = ConsoleLaunchRequest.parse([url]);
      expect(r.canOpen, isTrue);
      expect(r.dbPath, db);
    });

    test('mode=edit is refused', () {
      final uri = Uri(scheme: 'zaadconsole', host: 'open', queryParameters: {'db': db, 'mode': 'edit'});
      expect(ConsoleLaunchRequest.parseUri(uri).canOpen, isFalse);
    });

    test('repeated query keys are refused', () {
      final uri = Uri.parse('zaadconsole://open?db=${Uri.encodeQueryComponent(db)}&db=x');
      expect(ConsoleLaunchRequest.parseUri(uri).canOpen, isFalse);
    });

    test('wrong scheme or host is refused', () {
      expect(ConsoleLaunchRequest.parseUri(Uri.parse('https://open?db=x')).canOpen, isFalse);
      expect(ConsoleLaunchRequest.parseUri(Uri.parse('zaadconsole://edit?db=x')).canOpen, isFalse);
    });
  });

  test('toArguments and toUri round-trip and always say readonly', () {
    final original = ConsoleLaunchRequest.parse([
      '--db', db, '--device-id', 'TERM-01', '--logs', logs, '--backups', backups, '--tenant', 't1',
    ]);
    final args = original.toArguments();
    expect(args.sublist(args.length - 2), ['--mode', 'readonly']);

    for (final copy in [
      ConsoleLaunchRequest.parse(args),
      ConsoleLaunchRequest.parseUri(original.toUri()),
    ]) {
      expect(copy.errors, isEmpty);
      expect(copy.dbPath, original.dbPath);
      expect(copy.deviceId, original.deviceId);
      expect(copy.logsDir, original.logsDir);
      expect(copy.backupsDir, original.backupsDir);
      expect(copy.tenantId, original.tenantId);
    }
  });
}
