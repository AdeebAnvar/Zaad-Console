import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/platform_support.dart';
import '../core/theme/app_theme.dart';
import '../features/compare/compare_cubit.dart';
import '../features/diagnostics/diagnostics_cubit.dart';
import '../features/health/health_cubit.dart';
import '../features/logs/logs_cubit.dart';
import '../features/orders/orders_cubit.dart';
import '../features/query_editor/query_editor_cubit.dart';
import '../features/tables/tables_cubit.dart';
import 'console_config.dart';
import 'console_edit_cubit.dart';
import 'console_section.dart';
import 'console_session_cubit.dart';
import 'console_shell.dart';
import 'unsupported_platform_screen.dart';

/// One console instance: opens [ConsoleConfig.dbPath] and scopes every
/// feature cubit to the open database, so section state survives tab
/// switches and is discarded only when the database changes.
class ZaadConsole extends StatefulWidget {
  const ZaadConsole({
    super.key,
    required this.config,
    this.initialSection = ConsoleSection.health,
    this.onExit,
  });

  final ConsoleConfig config;
  final ConsoleSection initialSection;
  final VoidCallback? onExit;

  @override
  State<ZaadConsole> createState() => _ZaadConsoleState();
}

class _ZaadConsoleState extends State<ZaadConsole> {
  late final ConsoleSessionCubit _session = ConsoleSessionCubit(
    logsDir: widget.config.logsDir,
    backupsDir: widget.config.backupsDir,
    posInstallDir: widget.config.posInstallDir,
  )..open(widget.config.zaadPosDir ?? widget.config.dbPath);
  late final ConsoleNavCubit _nav = ConsoleNavCubit(widget.initialSection);
  late final ConsoleEditCubit _edit = ConsoleEditCubit(
    config: widget.config,
    session: _session,
  );

  @override
  void dispose() {
    _edit.close();
    _session.close();
    _nav.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!PlatformSupport.supportsLocalDatabase) {
      return const UnsupportedPlatformScreen();
    }

    return Theme(
      data: AppTheme.light(),
      child: RepositoryProvider.value(
        value: widget.config,
        child: MultiBlocProvider(
          providers: [
            BlocProvider.value(value: _session),
            BlocProvider.value(value: _nav),
            BlocProvider.value(value: _edit),
          ],
          child: BlocConsumer<ConsoleSessionCubit, ConsoleSessionState>(
            listenWhen: (a, b) => a.db != b.db || a.error != b.error,
            listener: (context, s) {
              if (s.error != null) {
                _nav.select(ConsoleSection.open);
              } else if (s.db != null && _nav.state == ConsoleSection.open) {
                _nav.select(ConsoleSection.health);
              }
            },
            buildWhen: (a, b) => a.db != b.db,
            builder: (context, s) => _FeatureScope(
              key: ObjectKey(s.db),
              session: s,
              child: ConsoleShell(onExit: widget.onExit),
            ),
          ),
        ),
      ),
    );
  }
}

class _FeatureScope extends StatelessWidget {
  const _FeatureScope({super.key, required this.session, required this.child});

  final ConsoleSessionState session;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final db = session.db;
    final edit = context.read<ConsoleEditCubit>();
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => CompareCubit(primary: db)),
        if (db != null) ...[
          BlocProvider(lazy: false, create: (_) => HealthCubit(db)),
          BlocProvider(lazy: false, create: (_) => DiagnosticsCubit(db)),
          BlocProvider(create: (_) => OrdersCubit(db)),
          BlocProvider(create: (_) => TablesCubit(db)),
          BlocProvider(create: (_) => QueryEditorCubit(db, edit: edit)),
          BlocProvider(create: (_) => LogsCubit(session.paths?.logFiles ?? const [])),
        ],
      ],
      child: child,
    );
  }
}
