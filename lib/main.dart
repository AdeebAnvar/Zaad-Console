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
      configFor: (request) {
        final api = request.tenantId != null && request.tenantId!.startsWith('http')
            ? request.tenantId
            : Platform.environment['ZAAD_API_BASE'];
        return ConsoleConfig(
          dbPath: request.dbPath!,
          zaadPosDir: request.dbPath,
          deviceId: request.deviceId ?? 'standalone-${Platform.localHostname}',
          logsDir: request.logsDir,
          backupsDir: request.backupsDir,
          tenantId: request.tenantId,
          apiBaseUrl: api,
          allowEditMode: api != null && api.isNotEmpty,
          allowPathEdit: true,
          unlockVerifier: api == null || api.isEmpty
              ? null
              : BackendSupportUnlockVerifier(apiBaseUrl: api),
          filePicker: picker,
        );
      },
    ),
  );
}
