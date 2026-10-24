import 'dart:io';

import 'package:flutter/material.dart';
import 'package:zaad_console/zaad_console.dart';

import 'launch_channel.dart';
import 'picked_file_resolver.dart';

/// Standalone Zaad Console. The POS starts it with
/// `--db <path> --device-id <id> [--logs <dir>] [--backups <dir>] [--tenant <id>]`;
/// without arguments the user picks a database.
void main(List<String> args) {
  WidgetsFlutterBinding.ensureInitialized();
  const picker = StandaloneFilePicker();
  runApp(
    ConsoleApp(
      filePicker: picker,
      initialLaunch: ConsoleLaunchRequest.parse(args),
      launchRequests: LaunchChannel().requests,
      configFor: (request) => ConsoleConfig(
        dbPath: request.dbPath!,
        deviceId: request.deviceId ?? 'standalone-${Platform.localHostname}',
        logsDir: request.logsDir,
        backupsDir: request.backupsDir,
        tenantId: request.tenantId,
        filePicker: picker,
      ),
    ),
  );
}
