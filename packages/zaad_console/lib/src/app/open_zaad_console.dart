import 'package:flutter/material.dart';

import 'console_config.dart';
import 'console_section.dart';
import 'zaad_console.dart';

/// Opens the console on the host [Navigator]. POS uses named routes, so this
/// does not require GoRouter.
Future<void> openZaadConsole(
  BuildContext context, {
  required ConsoleConfig config,
  ConsoleSection initialSection = ConsoleSection.health,
}) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (routeContext) => ZaadConsole(
        config: config,
        initialSection: initialSection,
        onExit: () => Navigator.of(routeContext).maybePop(),
      ),
    ),
  );
}
