# zaad_console

ZaadPOS database console. Embed it in the POS with Navigator
(`openZaadConsole` / `ZaadConsole`) or run it standalone (see the repo root).

The POS opens the console in-process on Windows, Android and iOS. It auto-fills
the ZaadPOS data folder and the POS install folder, shows the logged-in branch
and users, and stays read-only until a support user unlocks edit mode against
the tenant backend. See [BACKEND_API.md](BACKEND_API.md).

## Embedding in the POS

```yaml
# POS pubspec.yaml
dependencies:
  zaad_console:
    path: ../zaad_console   # or a git dependency
```

```dart
import 'package:zaad_console/zaad_console.dart';

await openZaadConsole(
  context,
  config: ConsoleConfig(
    dbPath: dbPath,
    zaadPosDir: zaadPosDir,
    posInstallDir: posInstallDir,
    deviceId: deviceId,
    apiBaseUrl: tenantApiBaseUrl,
    allowEditMode: true,
    allowPathEdit: true,
    unlockVerifier: BackendSupportUnlockVerifier(apiBaseUrl: tenantApiBaseUrl),
    filePicker: hostFilePicker,
  ),
);
```

Named-route hosts can push a screen that builds `ZaadConsole` with the same
config. The close button pops back to the POS.

`consoleRoutes` / `ConsoleLauncherButton` remain available for GoRouter hosts
and still honour `--dart-define=ENABLE_CONSOLE=true`. The POS named-route
integration does not use that flag.

### Embedded vs standalone

| | Embedded (POS) | Standalone |
|---|---|---|
| Database | auto-filled ZaadPOS `local/pos.sqlite` | picked by the user |
| Folders | ZaadPOS + POS install, click to correct | same, plus file picker |
| File picker | host picker when path edit is on | `ConsoleConfig.filePicker` |
| Edit mode | support unlock via tenant API | same, when `ZAAD_API_BASE` is set |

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
