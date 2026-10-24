import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;

/// Platform capabilities without importing dart:io (safe for tooling).
abstract final class PlatformSupport {
  static bool get isWeb => kIsWeb;

  static bool get isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static bool get isIOS =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  static bool get isMobile => isAndroid || isIOS;

  static bool get isDesktop =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.macOS);

  /// Local SQLite via dart:io is not available on web.
  static bool get supportsLocalDatabase => !kIsWeb;

  static String get sqlRunHint =>
      isMobile ? 'Read-only · Tap Run to execute' : 'Read-only · Ctrl+Enter to run';
}
