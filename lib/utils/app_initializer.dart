import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:sqlite3_flutter_libs/sqlite3_flutter_libs.dart';

/// Native SQLite library setup for mobile and desktop embedders.
Future<void> initializePlatformBindings() async {
  if (kIsWeb) return;
  if (Platform.isAndroid) {
    await applyWorkaroundToOpenSqlite3OnOldAndroidVersions();
  }
}
