import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

enum ConsoleSection {
  open('Open', Icons.folder_open_rounded),
  health('Health', Icons.favorite_outline_rounded),
  diagnostics('Diagnostics', Icons.rule_folder_rounded),
  orders('Orders', Icons.receipt_long_rounded),
  tables('Tables', Icons.table_chart_outlined),
  queryEditor('SQL', Icons.terminal_rounded),
  logs('Logs', Icons.description_outlined),
  compare('Compare', Icons.compare_arrows_rounded);

  const ConsoleSection(this.label, this.icon);

  final String label;
  final IconData icon;

  static ConsoleSection? byName(String? name) {
    for (final s in values) {
      if (s.name == name) return s;
    }
    return null;
  }
}

class ConsoleNavCubit extends Cubit<ConsoleSection> {
  ConsoleNavCubit([super.initial = ConsoleSection.health]);

  void select(ConsoleSection section) => emit(section);
}
