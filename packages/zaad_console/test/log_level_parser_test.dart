import 'package:flutter_test/flutter_test.dart';

import 'package:zaad_console/src/features/logs/log_level_parser.dart';

void main() {
  group('LogLevelParser - structured JSON (app.log)', () {
    test('parses ERROR level from JSON line', () {
      const line = '{"timestamp":"2024-07-25T22:45:01.234Z","level":"ERROR",'
          '"logger":"KotSaveTiming","message":"Save timeout exceeded 5000ms for order #4421"}';
      expect(LogLevelParser.parseStructured(line), LogLevel.error);
    });

    test('parses WARN level from JSON line', () {
      const line = '{"timestamp":"2024-07-25T22:44:30.100Z","level":"WARNING",'
          '"logger":"SyncEngine","message":"Retry attempt 3 for batch upload"}';
      expect(LogLevelParser.parseStructured(line), LogLevel.warn);
    });

    test('parses INFO level from JSON line', () {
      const line = '{"timestamp":"2024-07-25T22:40:00.000Z","level":"INFO",'
          '"logger":"App","message":"Application started successfully"}';
      expect(LogLevelParser.parseStructured(line), LogLevel.info);
    });

    test('parses DEBUG level from JSON line', () {
      const line = '{"timestamp":"2024-07-25T22:40:00.500Z","level":"DEBUG",'
          '"logger":"DB","message":"Query executed in 12ms"}';
      expect(LogLevelParser.parseStructured(line), LogLevel.debug);
    });

    test('handles SEVERE as error', () {
      const line = '{"timestamp":"2024-07-25T23:00:00.000Z","level":"SEVERE",'
          '"logger":"Isolate","message":"Unhandled exception in background isolate"}';
      expect(LogLevelParser.parseStructured(line), LogLevel.error);
    });

    test('falls back to generic when JSON is malformed', () {
      const line = '{"timestamp":"2024-07-25T23:00:00.000Z","level": ERROR broken json';
      expect(LogLevelParser.parseStructured(line), LogLevel.error);
    });

    test('non-JSON line with ERROR keyword detected generically', () {
      const line = '2024-07-25 22:50:12 ERROR: Database connection lost';
      expect(LogLevelParser.parseStructured(line), LogLevel.error);
    });

    test('plain-text POS failures are errors even without the word ERROR', () {
      expect(
        LogLevelParser.parseStructured(
          '2027-01-01T21:48:39.684756 [Notifications] reverb drop ["reason":"connect failed: SocketException: Failed host lookup: \'restaurant-dev.zaad2.com\' (OS Error: No such host is known, errno = 11001)","retry_in_ms":60000]',
        ),
        LogLevel.error,
      );
      expect(
        LogLevelParser.parseStructured(
          '2027-01-01T18:56:07.433850 · [lan_hub_health] fetch failed: ClientException',
        ),
        LogLevel.error,
      );
      expect(
        LogLevelParser.parseStructured(
          '[BackupService] order count dropped (10 vs best 3798) — possible corrupt live DB',
        ),
        LogLevel.error,
      );
      expect(
        LogLevelParser.parseStructured('hub health tick timed out after 8s'),
        LogLevel.error,
      );
      expect(
        LogLevelParser.parseStructured('Reverb handshake returned 502'),
        LogLevel.error,
      );
      expect(
        LogLevelParser.parseStructured('2026-12-30T17:42:43.908081 POS started'),
        LogLevel.info,
      );
    });

    test('empty line returns unknown', () {
      expect(LogLevelParser.parseStructured(''), LogLevel.unknown);
      expect(LogLevelParser.parseStructured('   '), LogLevel.unknown);
    });
  });

  group('LogLevelParser - hub-node.log pattern detection', () {
    test('detects uncaught exception', () {
      const line = '[2024-07-25 23:12:45] uncaught exception: Cannot read properties of null';
      expect(LogLevelParser.parseHubNode(line), LogLevel.error);
    });

    test('detects unhandled rejection', () {
      const line = '2024-07-25T23:12:45.000Z Unhandled Rejection at: Promise { <rejected> }';
      expect(LogLevelParser.parseHubNode(line), LogLevel.error);
    });

    test('detects EBUSY error from real hub crash', () {
      const line = '[2024-07-25 23:15:02] Error: EBUSY: resource busy or locked, open \'pos.sqlite\'';
      expect(LogLevelParser.parseHubNode(line), LogLevel.error);
    });

    test('detects ERR_OUT_OF_RANGE from real hub crash', () {
      const line = 'RangeError [ERR_OUT_OF_RANGE]: The value of "offset" is out of range. '
          'It must be >= 0 and <= 1234. Received 5678';
      expect(LogLevelParser.parseHubNode(line), LogLevel.error);
    });

    test('detects missing module / MODULE_NOT_FOUND', () {
      const line = "Error: Cannot find module './routes/sync_handler'";
      expect(LogLevelParser.parseHubNode(line), LogLevel.error);

      const line2 = "Error [MODULE_NOT_FOUND]: Cannot find module '@zaadpos/shared'";
      expect(LogLevelParser.parseHubNode(line2), LogLevel.error);
    });

    test('detects TypeError from real crash', () {
      const line = 'TypeError: Cannot read properties of undefined (reading \'order_id\')';
      expect(LogLevelParser.parseHubNode(line), LogLevel.error);
    });

    test('detects FATAL ERROR (heap out of memory)', () {
      const line = 'FATAL ERROR: CALL_AND_RETRY_LAST Allocation failed - '
          'JavaScript heap out of memory';
      expect(LogLevelParser.parseHubNode(line), LogLevel.error);
    });

    test('detects SQLITE_BUSY', () {
      const line = '[2024-07-25 23:20:00] SQLITE_BUSY: database is locked';
      expect(LogLevelParser.parseHubNode(line), LogLevel.error);
    });

    test('detects process exited with non-zero code', () {
      const line = 'process exited with code 1';
      expect(LogLevelParser.parseHubNode(line), LogLevel.error);

      const line0 = 'process exited with code 0';
      expect(LogLevelParser.parseHubNode(line0), LogLevel.info);
    });

    test('detects warning patterns', () {
      const line = '[2024-07-25 23:10:00] warning: connection pool nearing limit (45/50)';
      expect(LogLevelParser.parseHubNode(line), LogLevel.warn);
    });

    test('detects deprecation warning', () {
      const line = 'DeprecationWarning: Buffer() is deprecated';
      expect(LogLevelParser.parseHubNode(line), LogLevel.warn);
    });

    test('detects timeout as warning', () {
      const line = '[2024-07-25 23:14:00] Request timeout after 30000ms for /api/sync';
      expect(LogLevelParser.parseHubNode(line), LogLevel.warn);
    });

    test('normal info lines stay at info level', () {
      const line = '[2024-07-25 23:00:00] Server listening on port 3210';
      expect(LogLevelParser.parseHubNode(line), LogLevel.info);
    });

    test('empty line returns unknown', () {
      expect(LogLevelParser.parseHubNode(''), LogLevel.unknown);
    });
  });

  group('LogLevelParser - generic (day_closing_reconcile.log)', () {
    test('detects ERROR keyword', () {
      const line = '2024-07-25 23:30:00 ERROR Reconciliation mismatch: '
          'expected 45200.00, got 45150.50';
      expect(LogLevelParser.parseGeneric(line), LogLevel.error);
    });

    test('detects WARN keyword', () {
      const line = '2024-07-25 23:30:01 WARN Cash drawer discrepancy: -49.50';
      expect(LogLevelParser.parseGeneric(line), LogLevel.warn);
    });

    test('detects INFO keyword', () {
      const line = '2024-07-25 23:30:02 INFO Day closing started for 2024-07-25';
      expect(LogLevelParser.parseGeneric(line), LogLevel.info);
    });

    test('line without level keyword defaults to info', () {
      const line = '2024-07-25 23:30:03 Processing 142 orders...';
      expect(LogLevelParser.parseGeneric(line), LogLevel.info);
    });

    test('empty line returns unknown', () {
      expect(LogLevelParser.parseGeneric(''), LogLevel.unknown);
    });
  });

  group('LogLevelParser.parserForFile', () {
    test('app.log uses structured parser', () {
      final parser = LogLevelParser.parserForFile('app.log');
      const jsonLine = '{"level":"ERROR","message":"test"}';
      expect(parser(jsonLine), LogLevel.error);
    });

    test('flutter_app.log uses structured parser', () {
      final parser = LogLevelParser.parserForFile('flutter_app.log');
      const jsonLine = '{"level":"WARN","message":"test"}';
      expect(parser(jsonLine), LogLevel.warn);
    });

    test('hub-node.log uses hub-node parser', () {
      final parser = LogLevelParser.parserForFile('hub-node.log');
      const line = 'TypeError: foo is not a function';
      expect(parser(line), LogLevel.error);
    });

    test('other logs use generic parser', () {
      final parser = LogLevelParser.parserForFile('day_closing_reconcile.log');
      const line = '2024-07-25 ERROR something broke';
      expect(parser(line), LogLevel.error);
    });
  });

  group('LogLevelFilter', () {
    test('all accepts everything', () {
      for (final level in LogLevel.values) {
        expect(LogLevelFilter.all.accepts(level), isTrue);
      }
    });

    test('warningsAndAbove filters info/debug/unknown', () {
      expect(LogLevelFilter.warningsAndAbove.accepts(LogLevel.error), isTrue);
      expect(LogLevelFilter.warningsAndAbove.accepts(LogLevel.warn), isTrue);
      expect(LogLevelFilter.warningsAndAbove.accepts(LogLevel.info), isFalse);
      expect(LogLevelFilter.warningsAndAbove.accepts(LogLevel.debug), isFalse);
      expect(LogLevelFilter.warningsAndAbove.accepts(LogLevel.unknown), isFalse);
    });

    test('errorsOnly only accepts error', () {
      expect(LogLevelFilter.errorsOnly.accepts(LogLevel.error), isTrue);
      expect(LogLevelFilter.errorsOnly.accepts(LogLevel.warn), isFalse);
      expect(LogLevelFilter.errorsOnly.accepts(LogLevel.info), isFalse);
      expect(LogLevelFilter.errorsOnly.accepts(LogLevel.debug), isFalse);
    });
  });

  group('Real-world KotSaveTiming output patterns', () {
    test('KotSaveTiming ERROR line from structured log', () {
      const line = '{"timestamp":"2024-07-25T22:45:01.234+0530","level":"ERROR",'
          '"logger":"KotSaveTiming","message":"KOT save exceeded threshold: '
          '8234ms for order #4421, items: 12, printer: Kitchen-1"}';
      expect(LogLevelParser.parseStructured(line), LogLevel.error);
    });

    test('KotSaveTiming WARN line from structured log', () {
      const line = '{"timestamp":"2024-07-25T22:44:55.000+0530","level":"WARNING",'
          '"logger":"KotSaveTiming","message":"KOT save slow: 3200ms for order #4420"}';
      expect(LogLevelParser.parseStructured(line), LogLevel.warn);
    });

    test('KotSaveTiming INFO line from structured log', () {
      const line = '{"timestamp":"2024-07-25T22:44:50.000+0530","level":"INFO",'
          '"logger":"KotSaveTiming","message":"KOT saved: 450ms for order #4419"}';
      expect(LogLevelParser.parseStructured(line), LogLevel.info);
    });
  });

  group('Real-world hub crash patterns from tonight', () {
    test('stack trace line detected as error', () {
      const line = '    at Object.<anonymous> (C:\\zaadpos\\server\\hub.js:142:15)';
      // Stack trace lines contain "Error:" context typically preceding them,
      // but standalone they are info. The key error line is the one with
      // the actual error message.
      expect(LogLevelParser.parseHubNode(line), LogLevel.info);
    });

    test('actual error line before stack trace', () {
      const line = 'Error: EBUSY: resource busy or locked, '
          "open 'C:\\zaadpos\\local\\pos.sqlite'";
      expect(LogLevelParser.parseHubNode(line), LogLevel.error);
    });

    test('RangeError with ERR_OUT_OF_RANGE', () {
      const line = 'RangeError [ERR_OUT_OF_RANGE]: The value of "length" is out of range. '
          'It must be >= 0 and <= 2147483647. Received 2147483648';
      expect(LogLevelParser.parseHubNode(line), LogLevel.error);
    });

    test('segmentation fault', () {
      const line = 'Segmentation fault (core dumped)';
      expect(LogLevelParser.parseHubNode(line), LogLevel.error);
    });
  });
}
