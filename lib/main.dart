import 'dart:io';

import 'package:flutter/material.dart';
import 'package:zaad_console/zaad_console.dart';

import 'picked_file_resolver.dart';

/// Standalone Zaad Console: the user picks a database with the file picker.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  const picker = StandaloneFilePicker();
  runApp(
    ConsoleApp(
      filePicker: picker,
      configFor: (dbPath) => ConsoleConfig(
        dbPath: dbPath,
        deviceId: 'standalone-${Platform.localHostname}',
        filePicker: picker,
      ),
    ),
  );
}
