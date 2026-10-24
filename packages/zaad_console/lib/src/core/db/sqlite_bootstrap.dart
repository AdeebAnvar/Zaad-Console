import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:sqlite3_flutter_libs/sqlite3_flutter_libs.dart';

bool _initialized = false;

/// Native SQLite library setup for mobile and desktop embedders. Safe to call
/// repeatedly; after the first success it returns without awaiting anything.
Future<void> initializePlatformBindings() async {
  if (_initialized || kIsWeb) return;
  if (Platform.isAndroid) {
    await applyWorkaroundToOpenSqlite3OnOldAndroidVersions();
  }
  _initialized = true;
}
