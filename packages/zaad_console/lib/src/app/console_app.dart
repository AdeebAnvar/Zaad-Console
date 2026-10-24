import 'dart:async';

import 'package:flutter/material.dart';

import '../core/db/pos_db_locator.dart';
import '../core/launch/console_launch_request.dart';
import '../core/launch/console_launch_validator.dart';
import '../core/platform_support.dart';
import '../core/theme/app_theme.dart';
import 'console_config.dart';
import 'console_section.dart';
import 'console_splash.dart';
import 'unsupported_platform_screen.dart';
import 'zaad_console.dart';

/// Standalone app: opens the database named by launch arguments, or lets the
/// user pick one.
class ConsoleApp extends StatefulWidget {
  const ConsoleApp({
    super.key,
    required this.filePicker,
    required this.configFor,
    this.initialLaunch = const ConsoleLaunchRequest(),
    this.launchRequests,
  });

  final ConsoleFilePicker filePicker;

  /// Builds the console configuration for an openable request (its
  /// [ConsoleLaunchRequest.dbPath] is set). Picked files arrive as a request
  /// with only `dbPath`.
  final ConsoleConfig Function(ConsoleLaunchRequest request) configFor;

  /// Parsed process arguments.
  final ConsoleLaunchRequest initialLaunch;

  /// Later launches forwarded by the platform runner (a second instance on
  /// Windows, a `zaadconsole://` URL on macOS). Each replaces the open database.
  final Stream<ConsoleLaunchRequest>? launchRequests;

  @override
  State<ConsoleApp> createState() => _ConsoleAppState();
}

class _ConsoleAppState extends State<ConsoleApp> {
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  ConsoleConfig? _config;
  String? _launchError;
  List<DetectedPosDb> _detected = const [];
  StreamSubscription<ConsoleLaunchRequest>? _launchSub;

  @override
  void initState() {
    super.initState();
    _launchSub = widget.launchRequests?.listen(_launch);
    if (widget.initialLaunch.isEmpty) {
      _detected = PosDbLocator.findAll();
    } else {
      _launch(widget.initialLaunch);
    }
  }

  @override
  void dispose() {
    _launchSub?.cancel();
    super.dispose();
  }

  Future<void> _launch(ConsoleLaunchRequest request) async {
    if (request.isEmpty) return;
    final validated = await ConsoleLaunchValidator.validate(request);
    if (!mounted) return;

    if (!validated.canOpen) {
      final message = 'Launch arguments rejected:\n• ${validated.errors.join('\n• ')}';
      if (_config != null) {
        _showSnack(message);
      } else {
        setState(() {
          _launchError = message;
          _detected = PosDbLocator.findAll();
        });
      }
      return;
    }

    setState(() {
      _launchError = null;
      _config = widget.configFor(validated);
    });
    if (validated.warnings.isNotEmpty) _showSnack(validated.warnings.join('\n'));
  }

  void _showSnack(String message) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _messenger.currentState?.showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 8)),
      );
    });
  }

  void _open(String path) => setState(() {
        _launchError = null;
        _config = widget.configFor(ConsoleLaunchRequest(dbPath: path));
      });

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
      scaffoldMessengerKey: _messenger,
      theme: AppTheme.light(),
      home: !PlatformSupport.supportsLocalDatabase
          ? const UnsupportedPlatformScreen()
          : config == null
              ? ConsoleSplash(
                  detected: _detected,
                  notice: _launchError,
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
