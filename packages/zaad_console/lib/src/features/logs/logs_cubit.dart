import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:path/path.dart' as p;

import '../../core/db/folder_resolver.dart';
import 'log_level_parser.dart';
import 'log_reader.dart';

class LogsState {
  const LogsState({
    this.logFiles = const [],
    this.selectedLog,
    this.readResult,
    this.loading = false,
    this.error,
    this.keyword = '',
    this.fromDate,
    this.toDate,
    this.isSearchActive = false,
    this.levelFilter = LogLevelFilter.all,
    this.tailEnabled = false,
    this.tailLines = const [],
  });

  final List<ZaadLogFile> logFiles;
  final ZaadLogFile? selectedLog;
  final LogReadResult? readResult;
  final bool loading;
  final String? error;
  final String keyword;
  final DateTime? fromDate;
  final DateTime? toDate;
  final bool isSearchActive;
  final LogLevelFilter levelFilter;
  final bool tailEnabled;
  final List<LogLine> tailLines;

  LogsState copyWith({
    ZaadLogFile? Function()? selectedLog,
    LogReadResult? readResult,
    bool? loading,
    String? Function()? error,
    String? keyword,
    DateTime? Function()? fromDate,
    DateTime? Function()? toDate,
    bool? isSearchActive,
    LogLevelFilter? levelFilter,
    bool? tailEnabled,
    List<LogLine>? tailLines,
  }) {
    return LogsState(
      logFiles: logFiles,
      selectedLog: selectedLog != null ? selectedLog() : this.selectedLog,
      readResult: readResult ?? this.readResult,
      loading: loading ?? this.loading,
      error: error != null ? error() : this.error,
      keyword: keyword ?? this.keyword,
      fromDate: fromDate != null ? fromDate() : this.fromDate,
      toDate: toDate != null ? toDate() : this.toDate,
      isSearchActive: isSearchActive ?? this.isSearchActive,
      levelFilter: levelFilter ?? this.levelFilter,
      tailEnabled: tailEnabled ?? this.tailEnabled,
      tailLines: tailLines ?? this.tailLines,
    );
  }
}

class LogsCubit extends Cubit<LogsState> {
  LogsCubit(List<ZaadLogFile> logFiles) : super(LogsState(logFiles: logFiles));

  StreamSubscription<List<LogLine>>? _tailSub;

  LogLevel Function(String)? get _levelParser {
    final log = state.selectedLog;
    if (log == null) return null;
    return LogLevelParser.parserForFile(p.basename(log.path));
  }

  void selectLog(ZaadLogFile log) {
    stopTail();
    emit(state.copyWith(
      selectedLog: () => log,
      isSearchActive: false,
      keyword: '',
      fromDate: () => null,
      toDate: () => null,
      error: () => null,
      levelFilter: LogLevelFilter.all,
    ));
    reload();
  }

  void deselect() {
    stopTail();
    emit(state.copyWith(selectedLog: () => null));
  }

  void reload() {
    final log = state.selectedLog;
    if (log == null) return;
    emit(state.copyWith(loading: true));
    try {
      final result = LogReader.read(log.path, maxLines: 2000, fromEnd: true, levelParser: _levelParser);
      emit(state.copyWith(readResult: result, loading: false));
    } catch (e) {
      emit(state.copyWith(error: () => e.toString(), loading: false));
    }
  }

  void search(String keyword) {
    final log = state.selectedLog;
    if (log == null) return;
    stopTail();

    final trimmed = keyword.trim();
    if (trimmed.isEmpty && state.fromDate == null && state.toDate == null) {
      emit(state.copyWith(isSearchActive: false, keyword: ''));
      reload();
      return;
    }

    emit(state.copyWith(isSearchActive: true, loading: true, keyword: trimmed));
    try {
      final result = LogReader.search(
        log.path,
        keyword: trimmed.isEmpty ? null : trimmed,
        from: state.fromDate,
        to: state.toDate,
        maxResults: 2000,
        levelParser: _levelParser,
      );
      emit(state.copyWith(readResult: result, loading: false));
    } catch (e) {
      emit(state.copyWith(error: () => e.toString(), loading: false));
    }
  }

  void setLevelFilter(LogLevelFilter filter) => emit(state.copyWith(levelFilter: filter));

  void setFromDate(DateTime? date) => emit(state.copyWith(fromDate: () => date));

  void setToDate(DateTime? date) => emit(state.copyWith(toDate: () => date));

  void clearDates() => emit(state.copyWith(fromDate: () => null, toDate: () => null));

  void toggleTail() => state.tailEnabled ? stopTail() : startTail();

  void startTail() {
    final log = state.selectedLog;
    if (log == null) return;
    emit(state.copyWith(tailEnabled: true, tailLines: const []));
    _tailSub = LogReader.tail(log.path, levelParser: _levelParser).listen((newLines) {
      if (!isClosed) emit(state.copyWith(tailLines: [...state.tailLines, ...newLines]));
    });
  }

  void stopTail() {
    _tailSub?.cancel();
    _tailSub = null;
    if (state.tailEnabled) emit(state.copyWith(tailEnabled: false));
  }

  @override
  Future<void> close() {
    _tailSub?.cancel();
    return super.close();
  }
}
