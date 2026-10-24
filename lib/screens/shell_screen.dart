import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/doctor_state.dart';
import '../widgets/animated_landing.dart';
import 'compare_screen.dart';
import 'diagnostics_screen.dart';
import 'health_screen.dart';
import 'logs/logs_screen.dart';
import 'open_screen.dart';
import 'order_search_screen.dart';
import 'sql_shell/sql_shell_screen.dart';
import 'tables/tables_screen.dart';

class ShellScreen extends StatelessWidget {
  const ShellScreen({super.key});

  static const _navItems = <(AppSection, String, IconData)>[
    (AppSection.open, 'Open', Icons.folder_open_rounded),
    (AppSection.health, 'Health', Icons.favorite_outline_rounded),
    (AppSection.diagnostics, 'Diagnostics', Icons.rule_folder_rounded),
    (AppSection.orderSearch, 'Orders', Icons.receipt_long_rounded),
    (AppSection.tables, 'Tables', Icons.table_chart_outlined),
    (AppSection.sqlShell, 'SQL', Icons.terminal_rounded),
    (AppSection.logs, 'Logs', Icons.description_outlined),
    (AppSection.compare, 'Compare', Icons.compare_arrows_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final state = context.watch<DoctorState>();
    final section = state.section;
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 720;
    final scheme = Theme.of(context).colorScheme;

    if (compact) {
      return Scaffold(
        appBar: AppBar(
          title: Text(_navItems[section.index].$2),
          leading: Builder(
            builder: (ctx) => IconButton(
              icon: const Icon(Icons.menu_rounded),
              onPressed: () => Scaffold.of(ctx).openDrawer(),
              tooltip: 'Menu',
            ),
          ),
        ),
        drawer: Drawer(
          child: _NavList(
            selected: section,
            onSelected: (s) {
              state.setSection(s);
              Navigator.of(context).pop();
            },
          ),
        ),
        body: SafeArea(child: _animatedSection(section)),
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
                onDestinationSelected: (i) => state.setSection(AppSection.values[i]),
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
                          'ZaadPOS\nDoctor',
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
                destinations: _navItems
                    .map(
                      (e) => NavigationRailDestination(
                        icon: Icon(e.$3),
                        selectedIcon: Icon(e.$3, fill: 1),
                        label: Text(e.$2),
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
                child: _animatedSection(section),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _animatedSection(AppSection section) {
    return SmoothSwitcher(
      transitionKey: section,
      child: _sectionBody(section),
    );
  }

  Widget _sectionBody(AppSection section) {
    return switch (section) {
      AppSection.open => const OpenScreen(),
      AppSection.health => const HealthScreen(),
      AppSection.diagnostics => const DiagnosticsScreen(),
      AppSection.orderSearch => const OrderSearchScreen(),
      AppSection.tables => const TablesScreen(),
      AppSection.sqlShell => const SqlShellScreen(),
      AppSection.logs => const LogsScreen(),
      AppSection.compare => const CompareScreen(),
    };
  }
}

class _NavList extends StatelessWidget {
  const _NavList({required this.selected, required this.onSelected});

  final AppSection selected;
  final ValueChanged<AppSection> onSelected;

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
              Text('ZaadPOS Doctor', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
              Text('Read-only diagnostics', style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
        for (final item in ShellScreen._navItems)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            child: ListTile(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              leading: Icon(item.$3),
              title: Text(item.$2),
              selected: selected == item.$1,
              selectedTileColor: scheme.primaryContainer.withValues(alpha: 0.5),
              onTap: () => onSelected(item.$1),
            ),
          ),
      ],
    );
  }
}
