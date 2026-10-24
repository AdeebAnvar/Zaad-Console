import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zaad_console/zaad_console.dart';

/// Tests run without `--dart-define=ENABLE_CONSOLE=true`, which is exactly the
/// production POS build where the console must be unreachable.
void main() {
  const config = ConsoleConfig(dbPath: 'unused.sqlite', deviceId: 'test-device');

  test('ENABLE_CONSOLE defaults to false', () {
    expect(kConsoleEnabled, isFalse);
  });

  test('consoleRoutes registers nothing when the console is disabled', () {
    expect(consoleRoutes(config: config), isEmpty);
  });

  testWidgets('ConsoleLauncherButton renders nothing when disabled, even for allowed roles', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: ConsoleLauncherButton(allowed: true)),
      ),
    );
    expect(find.byType(TextButton), findsNothing);
    expect(find.text('Console'), findsNothing);
  });
}
