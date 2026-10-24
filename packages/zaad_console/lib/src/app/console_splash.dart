import 'package:flutter/material.dart';

import '../core/db/pos_db_locator.dart';
import '../shared/widgets/animated_landing.dart';
import '../shared/widgets/detected_databases.dart';

/// Standalone landing: animated logo, databases found on this device, and
/// manual pick actions.
class ConsoleSplash extends StatefulWidget {
  const ConsoleSplash({
    super.key,
    required this.detected,
    required this.onOpenPath,
    required this.onRescan,
    required this.onPickFile,
    required this.onPickFolder,
    this.notice,
  });

  final List<DetectedPosDb> detected;

  /// Shown above the actions, e.g. why launch arguments were rejected.
  final String? notice;
  final ValueChanged<String> onOpenPath;
  final VoidCallback onRescan;
  final VoidCallback onPickFile;
  final VoidCallback onPickFolder;

  @override
  State<ConsoleSplash> createState() => _ConsoleSplashState();
}

class _ConsoleSplashState extends State<ConsoleSplash>
    with TickerProviderStateMixin {
  bool _showActions = false;
  late final AnimationController _logoController;
  late final Animation<double> _logoScale;
  late final Animation<double> _logoOpacity;

  @override
  void initState() {
    super.initState();
    _logoController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _logoScale = Tween<double>(begin: 0.82, end: 1).animate(
      CurvedAnimation(parent: _logoController, curve: Curves.easeOutBack),
    );
    _logoOpacity = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(
        parent: _logoController,
        curve: const Interval(0, 0.6, curve: Curves.easeOut),
      ),
    );
    _logoController.forward();

    Future<void>.delayed(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _showActions = true);
    });
  }

  @override
  void dispose() {
    _logoController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _LandingSplash(
      logoScale: _logoScale,
      logoOpacity: _logoOpacity,
      actions: AnimatedSwitcher(
        duration: const Duration(milliseconds: 400),
        child: _showActions
            ? ConstrainedBox(
                key: const ValueKey('actions'),
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (widget.notice != null) ...[
                      _Notice(message: widget.notice!),
                      const SizedBox(height: 16),
                    ],
                    DetectedDatabasesList(
                      databases: widget.detected,
                      onOpen: widget.onOpenPath,
                      onRescan: widget.onRescan,
                    ),
                    const SizedBox(height: 20),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      alignment: WrapAlignment.center,
                      children: [
                        OutlinedButton.icon(
                          onPressed: widget.onPickFile,
                          icon: const Icon(Icons.storage_rounded),
                          label: const Text('Pick pos.sqlite…'),
                        ),
                        OutlinedButton.icon(
                          onPressed: widget.onPickFolder,
                          icon: const Icon(Icons.folder_open_rounded),
                          label: const Text('Pick ZaadPOS folder…'),
                        ),
                      ],
                    ),
                  ],
                ),
              )
            : const SizedBox(
                key: ValueKey('progress'),
                width: 28,
                height: 28,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.errorContainer.withValues(alpha: 0.35),
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: SelectableText(
          message,
          style: TextStyle(color: scheme.onErrorContainer, height: 1.45),
        ),
      ),
    );
  }
}

class _LandingSplash extends StatelessWidget {
  const _LandingSplash({
    required this.logoScale,
    required this.logoOpacity,
    required this.actions,
  });

  final Animation<double> logoScale;
  final Animation<double> logoOpacity;
  final Widget actions;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              scheme.primary.withValues(alpha: 0.08),
              scheme.surface,
              scheme.primaryContainer.withValues(alpha: 0.25),
            ],
          ),
        ),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: AnimatedLanding(
              delay: Duration.zero,
              duration: const Duration(milliseconds: 700),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FadeTransition(
                    opacity: logoOpacity,
                    child: ScaleTransition(
                      scale: logoScale,
                      child: Container(
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: scheme.primary.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: scheme.primary.withValues(alpha: 0.15),
                              blurRadius: 40,
                              spreadRadius: 4,
                            ),
                          ],
                        ),
                        child: Icon(
                          Icons.medical_services_rounded,
                          size: 56,
                          color: scheme.primary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),
                  Text(
                    'Zaad Console',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Read-only diagnostics for pos.sqlite',
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 40),
                  actions,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
