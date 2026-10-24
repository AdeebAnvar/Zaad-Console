import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'console_routes.dart';

/// Drop-in POS button that pushes the console route. Renders nothing unless
/// the build has `ENABLE_CONSOLE=true` and the host's role check passes.
class ConsoleLauncherButton extends StatelessWidget {
  const ConsoleLauncherButton({
    super.key,
    required this.allowed,
    this.path = '/console',
    this.label = 'Console',
    this.compact = false,
  });

  /// Host role check, e.g. `user.isManager || user.isSupport`.
  final bool allowed;
  final String path;
  final String label;

  /// Icon-only button for app bars.
  final bool compact;

  static const _icon = Icon(Icons.medical_services_outlined);

  @override
  Widget build(BuildContext context) {
    if (!kConsoleEnabled || !allowed) return const SizedBox.shrink();

    void open() => GoRouter.of(context).push(path);

    if (compact) {
      return IconButton(tooltip: label, icon: _icon, onPressed: open);
    }
    return TextButton.icon(onPressed: open, icon: _icon, label: Text(label));
  }
}
