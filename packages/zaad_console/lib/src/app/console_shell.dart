import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../features/compare/compare_screen.dart';
import '../features/diagnostics/diagnostics_screen.dart';
import '../features/health/health_screen.dart';
import '../features/logs/logs_screen.dart';
import '../features/open/open_screen.dart';
import '../features/orders/orders_screen.dart';
import '../features/query_editor/query_editor_screen.dart';
import '../features/tables/tables_screen.dart';
import 'console_identity_bar.dart';
import 'console_section.dart';

class ConsoleShell extends StatefulWidget {
  const ConsoleShell({super.key, this.onExit});

  /// Leaves the console (pop back to the host, or back to the standalone landing).
  final VoidCallback? onExit;

  @override
  State<ConsoleShell> createState() => _ConsoleShellState();
}

class _ConsoleShellState extends State<ConsoleShell> {
  /// Keeps the section stack mounted when the layout flips between drawer and rail.
  final _bodyKey = GlobalKey();
  final _visited = <ConsoleSection>{};

  @override
  Widget build(BuildContext context) {
    final nav = context.read<ConsoleNavCubit>();
    final section = context.watch<ConsoleNavCubit>().state;
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 720;
    final scheme = Theme.of(context).colorScheme;

    _visited.add(section);
    final body = Column(
      children: [
        const ConsoleIdentityBar(),
        Expanded(
          child: KeyedSubtree(
            key: _bodyKey,
            child: IndexedStack(
              index: section.index,
              sizing: StackFit.expand,
              children: [
                for (final s in ConsoleSection.values)
                  _visited.contains(s) ? _sectionBody(s) : const SizedBox.shrink(),
              ],
            ),
          ),
        ),
      ],
    );

    if (compact) {
      return Scaffold(
        appBar: AppBar(
          title: Text(section.label),
          leading: Builder(
            builder: (ctx) => IconButton(
              icon: const Icon(Icons.menu_rounded),
              onPressed: () => Scaffold.of(ctx).openDrawer(),
              tooltip: 'Menu',
            ),
          ),
          actions: [
            if (widget.onExit != null)
              IconButton(
                icon: const Icon(Icons.close_rounded),
                onPressed: widget.onExit,
                tooltip: 'Close console',
              ),
          ],
        ),
        drawer: Drawer(
          child: _NavList(
            selected: section,
            onSelected: (s) {
              nav.select(s);
              Navigator.of(context).pop();
            },
          ),
        ),
        body: SafeArea(child: body),
      );
    }

    final extended = width >= 1100;

    return Scaffold(
      body: SafeArea(
        child: Row(
          children: [
            Container(
              width: extended ? 200 : 80,
              decoration: BoxDecoration(
                color: scheme.surface,
                border: Border(
                  right: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.45)),
                ),
                boxShadow: [
                  BoxShadow(
                    color: scheme.shadow.withValues(alpha: 0.04),
                    blurRadius: 12,
                    offset: const Offset(2, 0),
                  ),
                ],
              ),
              child: NavigationRail(
                selectedIndex: section.index,
                onDestinationSelected: (i) => nav.select(ConsoleSection.values[i]),
                extended: extended,
                minExtendedWidth: 200,
                labelType: extended ? NavigationRailLabelType.none : NavigationRailLabelType.selected,
                leading: Padding(
                  padding: const EdgeInsets.only(top: 20, bottom: 12),
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: scheme.primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(Icons.medical_services_rounded, size: 28, color: scheme.primary),
                      ),
                      if (extended) ...[
                        const SizedBox(height: 10),
                        Text(
                          'Zaad\nConsole',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: scheme.onSurface,
                            height: 1.2,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                trailing: widget.onExit == null
                    ? null
                    : Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: IconButton(
                          icon: const Icon(Icons.close_rounded),
                          onPressed: widget.onExit,
                          tooltip: 'Close console',
                        ),
                      ),
                destinations: ConsoleSection.values
                    .map(
                      (s) => NavigationRailDestination(
                        icon: Icon(s.icon),
                        selectedIcon: Icon(s.icon, fill: 1),
                        label: Text(s.label),
                      ),
                    )
                    .toList(),
              ),
            ),
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      scheme.surface,
                      scheme.surfaceContainerLowest.withValues(alpha: 0.5),
                    ],
                  ),
                ),
                child: body,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionBody(ConsoleSection section) {
    return switch (section) {
      ConsoleSection.open => const OpenScreen(),
      ConsoleSection.health => const HealthScreen(),
      ConsoleSection.diagnostics => const DiagnosticsScreen(),
      ConsoleSection.orders => const OrdersScreen(),
      ConsoleSection.tables => const TablesScreen(),
      ConsoleSection.queryEditor => const QueryEditorScreen(),
      ConsoleSection.logs => const LogsScreen(),
      ConsoleSection.compare => const CompareScreen(),
    };
  }
}

class _NavList extends StatelessWidget {
  const _NavList({required this.selected, required this.onSelected});

  final ConsoleSection selected;
  final ValueChanged<ConsoleSection> onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        DrawerHeader(
          margin: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: LinearGradient(
              colors: [
                scheme.primaryContainer.withValues(alpha: 0.7),
                scheme.primary.withValues(alpha: 0.08),
              ],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Icon(Icons.medical_services_rounded, size: 36, color: scheme.primary),
              const SizedBox(height: 10),
              Text('Zaad Console', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
              Text('Read-only diagnostics', style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
        for (final s in ConsoleSection.values)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            child: ListTile(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              leading: Icon(s.icon),
              title: Text(s.label),
              selected: selected == s,
              selectedTileColor: scheme.primaryContainer.withValues(alpha: 0.5),
              onTap: () => onSelected(s),
            ),
          ),
      ],
    );
  }
}
