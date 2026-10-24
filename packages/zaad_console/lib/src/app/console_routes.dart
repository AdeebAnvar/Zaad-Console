import 'package:go_router/go_router.dart';

import 'console_config.dart';
import 'console_section.dart';
import 'zaad_console.dart';

/// Build-time switch: `--dart-define=ENABLE_CONSOLE=true`. When false, the
/// embedded console routes and launcher compile away.
const bool kConsoleEnabled = bool.fromEnvironment('ENABLE_CONSOLE');

/// Routes for embedding the console in a host GoRouter. Open it with
/// `context.push('/console')`; `/console?section=orders` opens a section.
List<RouteBase> consoleRoutes({required ConsoleConfig config, String path = '/console'}) {
  if (!kConsoleEnabled) return const [];
  return [
    GoRoute(
      path: path,
      builder: (context, state) => ZaadConsole(
        config: config,
        initialSection:
            ConsoleSection.byName(state.uri.queryParameters['section']) ?? ConsoleSection.health,
        onExit: () {
          final router = GoRouter.of(context);
          if (router.canPop()) {
            router.pop();
          } else {
            router.go('/');
          }
        },
      ),
    ),
  ];
}
