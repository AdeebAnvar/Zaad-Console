/// Zaad Console: read-only ZaadPOS database console, embeddable in the POS
/// (GoRouter) or run standalone.
library;

export 'src/app/console_app.dart' show ConsoleApp;
export 'src/app/console_config.dart' show ConsoleConfig, ConsoleFilePicker;
export 'src/app/console_launcher_button.dart' show ConsoleLauncherButton;
export 'src/app/console_routes.dart' show consoleRoutes, kConsoleEnabled;
export 'src/core/launch/console_launch_request.dart' show ConsoleLaunchRequest;
export 'src/core/launch/console_launch_validator.dart' show ConsoleLaunchValidator;
export 'src/core/security/console_unlock_verifier.dart' show ConsoleUnlockVerifier;
