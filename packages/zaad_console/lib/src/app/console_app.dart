import 'package:flutter/material.dart';

import '../core/db/pos_db_locator.dart';
import '../core/platform_support.dart';
import '../core/theme/app_theme.dart';
import 'console_config.dart';
import 'console_section.dart';
import 'console_splash.dart';
import 'unsupported_platform_screen.dart';
import 'zaad_console.dart';

/// Standalone desktop/mobile app: pick a database, then run the console.
class ConsoleApp extends StatefulWidget {
  const ConsoleApp({super.key, required this.filePicker, required this.configFor});

  final ConsoleFilePicker filePicker;

  /// Builds the console configuration for a picked `pos.sqlite` or folder.
  final ConsoleConfig Function(String dbPath) configFor;

  @override
  State<ConsoleApp> createState() => _ConsoleAppState();
}

class _ConsoleAppState extends State<ConsoleApp> {
  ConsoleConfig? _config;
  List<DetectedPosDb> _detected = PosDbLocator.findAll();

  void _open(String path) => setState(() => _config = widget.configFor(path));

  Future<void> _pick(Future<String?> Function() picker) async {
    final path = await picker();
    if (path != null && mounted) _open(path);
  }

  void _rescan() => setState(() => _detected = PosDbLocator.findAll());

  @override
  Widget build(BuildContext context) {
    final config = _config;
    return MaterialApp(
      title: 'Zaad Console',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: !PlatformSupport.supportsLocalDatabase
          ? const UnsupportedPlatformScreen()
          : config == null
              ? ConsoleSplash(
                  detected: _detected,
                  onOpenPath: _open,
                  onRescan: _rescan,
                  onPickFile: () => _pick(() => widget.filePicker.pickDatabase()),
                  onPickFolder: () => _pick(() => widget.filePicker.pickFolder()),
                )
              : ZaadConsole(
                  key: ObjectKey(config),
                  config: config,
                  initialSection: ConsoleSection.health,
                  onExit: () => setState(() {
                    _config = null;
                    _detected = PosDbLocator.findAll();
                  }),
                ),
    );
  }
}
