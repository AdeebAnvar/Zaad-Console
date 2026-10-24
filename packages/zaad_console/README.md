# zaad_console

Read-only ZaadPOS database console. Embed it in the POS (in-process, GoRouter)
or run it standalone (see the repo root).

## Embedding in the POS

```yaml
# POS pubspec.yaml
dependencies:
  zaad_console:
    path: ../zaad_console   # or a git dependency
```

```dart
import 'package:zaad_console/zaad_console.dart';

final router = GoRouter(
  routes: [
    ...posRoutes,
    ...consoleRoutes(
      config: ConsoleConfig(
        dbPath: appDatabasePath,          // the POS's own pos.sqlite
        logsDir: appLogsDir,              // optional
        backupsDir: appBackupsDir,        // optional, read-only
        deviceId: deviceInfo.id,
        protectedTables: {'sync_outbox', 'sync_inbox'},
      ),
    ),
  ],
);

// Anywhere in the POS UI — renders nothing unless both gates pass:
ConsoleLauncherButton(allowed: currentUser.isManager)
```

`ConsoleLauncherButton` pushes `/console`; you can also call
`context.push('/console')` or `context.push('/console?section=orders')`.
The console's close button pops back to the POS.

### Desktop: launch the standalone console instead

On Windows and macOS the POS starts the separate console app rather than
embedding it. Build the arguments with the same parser the console uses:

```dart
final request = ConsoleLaunchRequest(
  dbPath: appDatabasePath,
  deviceId: deviceInfo.id,
  logsDir: appLogsDir,
  backupsDir: appBackupsDir,
);
await Process.start(consoleExePath, request.toArguments()); // Windows
// macOS: launchUrl(request.toUri())  ->  zaadconsole://open?...
```

### Build flag

The console is compiled out unless the POS is built with:

```sh
flutter run   --dart-define=ENABLE_CONSOLE=true
flutter build windows --dart-define=ENABLE_CONSOLE=true
```

Without it, `consoleRoutes` returns no routes and `ConsoleLauncherButton`
renders nothing, regardless of the role check.

### Embedded vs standalone

| | Embedded (POS) | Standalone |
|---|---|---|
| Database | `ConsoleConfig.dbPath` only | picked by the user |
| File picker | none (`filePicker: null`) | `ConsoleConfig.filePicker` |
| Compare second DB / save reports | hidden | available |

The package itself does not depend on `file_picker` or `path_provider`, so the
POS doesn't pick up their plugins, sandbox entitlements or storage permissions.

### Dependencies

`flutter_bloc` (`>=8.1 <10`) and `go_router` (`>=14 <18`) use wide ranges so
the POS keeps its own pinned versions. The console uses `sqlite3` +
`sqlite3_flutter_libs`; if the POS uses SQLCipher (`sqlcipher_flutter_libs`)
instead, the two native libraries conflict and need reconciling.

## Development

```sh
flutter test
flutter analyze
```

Layout:

```
lib/
  zaad_console.dart        public API
  src/app/                 ZaadConsole scope, shell, routes, launcher, standalone ConsoleApp
  src/core/db/             PosDb (read-only), queries, folder resolver
  src/core/launch/         ConsoleLaunchRequest (args / URL parsing), validator
  src/core/sql/            SqlRunner
  src/core/security/       ConsoleUnlockVerifier
  src/core/theme/          theme
  src/features/<section>/  screen + cubit per section
  src/shared/widgets/      shared UI
```
