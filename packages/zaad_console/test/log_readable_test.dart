import 'package:flutter_test/flutter_test.dart';
import 'package:zaad_console/src/features/logs/log_level_parser.dart';
import 'package:zaad_console/src/features/logs/log_readable.dart';
import 'package:zaad_console/src/features/logs/log_reader.dart';

void main() {
  test('ordinary pull lines show a readable definition', () {
    const line = LogLine(
      lineNumber: 12,
      text: '{"at":"2026-12-30T17:43:31.284540","event":"pull_start","force_full":false,"defer_lan_mirror":true}',
    );
    expect(displayLogLine(line), contains('Cloud pull started'));
    expect(displayLogLine(line), contains('pull_start'));
    expect(displayLogLine(line), contains('force_full false'));
  });

  test('ordinary tagged lines show a readable definition', () {
    const line = LogLine(
      lineNumber: 1,
      text: '2026-12-30T17:42:43.908081 POS started',
    );
    expect(displayLogLine(line), contains('POS application started'));
  });

  test('exception lines keep the exact original text', () {
    const raw =
        '2026-12-30T17:42:57.942862 [lan_hub_health] fetch failed (192.168.1.4:3001): ClientException with SocketException: The remote computer refused the network connection (OS Error: The remote computer refused the network connection, errno = 1225), address = 192.168.1.4, port = 55327, uri=http://192.168.1.4:3001/health';
    const line = LogLine(lineNumber: 27, text: raw, level: LogLevel.error);
    expect(displayLogLine(line), raw);
    expect(line.lineNumber, 27);
  });

  test('push failure JSON keeps the exact exception message', () {
    const raw =
        '{"at":"2026-12-19T14:48:50.819497","event":"push_dio_error","type":"connectionTimeout","status":null,"message":"The request connection took longer than 0:00:30.000000 and it was aborted. To get rid of this exception, try raising the RequestOptions.connectTimeout above the duration of 0:00:30.000000 or improve the response time of the server.","body":null}';
    const line = LogLine(lineNumber: 3, text: raw);
    expect(isExceptionLogLine(raw), isTrue);
    expect(displayLogLine(line), raw);
    expect(displayLogLine(line), contains('connectionTimeout'));
    expect(displayLogLine(line), contains('RequestOptions.connectTimeout'));
  });

  test('stack frames stay exact', () {
    const raw = '    at Object.<anonymous> (C:\\zaadpos\\server\\hub.js:142:15)';
    const line = LogLine(lineNumber: 88, text: raw);
    expect(displayLogLine(line), raw);
  });
}
