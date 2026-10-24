import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'log_level_parser.dart';

/// Metadata about a discovered log file.
class LogFileInfo {
  LogFileInfo({
    required this.path,
    required this.label,
    required this.sizeBytes,
    required this.lastModified,
  });

  final String path;
  final String label;
  final int sizeBytes;
  final DateTime lastModified;

  String get fileName => p.basename(path);
}

/// A single parsed/raw line from a log file with optional timestamp extraction.
class LogLine {
  const LogLine({
    required this.lineNumber,
    required this.text,
    this.timestamp,
    this.level = LogLevel.unknown,
  });

  final int lineNumber;
  final String text;
  final DateTime? timestamp;
  final LogLevel level;
}

/// Result of reading/searching a log file.
class LogReadResult {
  const LogReadResult({
    required this.lines,
    required this.totalLines,
    this.truncated = false,
  });

  final List<LogLine> lines;
  final int totalLines;
  final bool truncated;
}

/// Read-only log file reader with search, filter, and tail-follow support.
///
/// IMPORTANT: This class NEVER opens files in write mode. All access is
/// strictly read-only to maintain Doctor's diagnostic-only contract.
class LogReader {
  LogReader._();

  static const int maxReadLines = 10000;

  /// Opens a log file READ-ONLY and returns metadata.
  /// Throws if the file does not exist or is not readable.
  static LogFileInfo getInfo(String path) {
    final file = File(path);
    if (!file.existsSync()) {
      throw FileSystemException('Log file not found', path);
    }
    final stat = file.statSync();
    return LogFileInfo(
      path: path,
      label: p.basename(path),
      sizeBytes: stat.size,
      lastModified: stat.modified,
    );
  }

  /// Reads up to [maxLines] lines from the file, starting from the end
  /// (tail behavior) or from the beginning.
  ///
  /// If [levelParser] is provided, each line's level is determined by it;
  /// otherwise lines get [LogLevel.unknown].
  ///
  /// File is opened READ-ONLY.
  static LogReadResult read(
    String path, {
    int maxLines = 1000,
    bool fromEnd = true,
    LogLevel Function(String)? levelParser,
  }) {
    final file = File(path);
    final raf = file.openSync(mode: FileMode.read);
    try {
      final length = raf.lengthSync();
      if (length == 0) {
        return const LogReadResult(lines: [], totalLines: 0);
      }

      final content = file.readAsStringSync();
      final rawLines = content.split('\n');
      // Remove trailing empty line from final newline
      if (rawLines.isNotEmpty && rawLines.last.isEmpty) {
        rawLines.removeLast();
      }

      final totalLines = rawLines.length;
      final cap = maxLines.clamp(1, maxReadLines);

      List<String> selected;
      int startLineNumber;
      bool truncated;

      if (fromEnd && totalLines > cap) {
        selected = rawLines.sublist(totalLines - cap);
        startLineNumber = totalLines - cap + 1;
        truncated = true;
      } else if (totalLines > cap) {
        selected = rawLines.sublist(0, cap);
        startLineNumber = 1;
        truncated = true;
      } else {
        selected = rawLines;
        startLineNumber = 1;
        truncated = false;
      }

      final lines = <LogLine>[];
      for (var i = 0; i < selected.length; i++) {
        lines.add(LogLine(
          lineNumber: startLineNumber + i,
          text: selected[i],
          timestamp: _parseTimestamp(selected[i]),
          level: levelParser?.call(selected[i]) ?? LogLevel.unknown,
        ));
      }

      return LogReadResult(
        lines: lines,
        totalLines: totalLines,
        truncated: truncated,
      );
    } finally {
      raf.closeSync();
    }
  }

  /// Searches a log file for lines matching [keyword] (case-insensitive).
  /// Optionally filters by timestamp range.
  static LogReadResult search(
    String path, {
    String? keyword,
    DateTime? from,
    DateTime? to,
    int maxResults = 500,
    LogLevel Function(String)? levelParser,
  }) {
    final file = File(path);
    final content = file.readAsStringSync();
    final rawLines = content.split('\n');
    if (rawLines.isNotEmpty && rawLines.last.isEmpty) {
      rawLines.removeLast();
    }

    final lowerKeyword = keyword?.toLowerCase();
    final results = <LogLine>[];
    var truncated = false;

    for (var i = 0; i < rawLines.length; i++) {
      final line = rawLines[i];
      final ts = _parseTimestamp(line);

      if (lowerKeyword != null && !line.toLowerCase().contains(lowerKeyword)) {
        continue;
      }
      if (from != null && ts != null && ts.isBefore(from)) continue;
      if (to != null && ts != null && ts.isAfter(to)) continue;

      results.add(LogLine(
        lineNumber: i + 1,
        text: line,
        timestamp: ts,
        level: levelParser?.call(line) ?? LogLevel.unknown,
      ));
      if (results.length >= maxResults) {
        truncated = true;
        break;
      }
    }

    return LogReadResult(
      lines: results,
      totalLines: rawLines.length,
      truncated: truncated,
    );
  }

  /// Creates a file-system watcher stream that emits new lines as they are
  /// appended to the log file. READ-ONLY — uses file length polling to detect
  /// new content.
  static Stream<List<LogLine>> tail(
    String path, {
    LogLevel Function(String)? levelParser,
  }) {
    return _TailStream(path, levelParser: levelParser).stream;
  }

  // Common timestamp patterns found in ZaadPOS logs:
  // ISO 8601: 2024-01-15T10:30:45.123Z or 2024-01-15 10:30:45
  // hub-node style: [2024-01-15 10:30:45] or 2024/01/15 10:30:45
  static final _tsPatterns = [
    RegExp(r'(\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}:\d{2})'),
    RegExp(r'\[(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2})\]'),
    RegExp(r'(\d{4}/\d{2}/\d{2} \d{2}:\d{2}:\d{2})'),
  ];

  static DateTime? _parseTimestamp(String line) {
    for (final pattern in _tsPatterns) {
      final match = pattern.firstMatch(line);
      if (match != null) {
        final raw = match.group(1)!.replaceAll('/', '-');
        return DateTime.tryParse(raw);
      }
    }
    return null;
  }
}

/// Internal tail-following implementation using periodic file-length polling.
/// We poll rather than rely on FileSystemEntity.watch() because Windows
/// FSE watchers can miss rapid writes to log files under rotation.
class _TailStream {
  _TailStream(this.path, {this.levelParser}) {
    _start();
  }

  final String path;
  final LogLevel Function(String)? levelParser;
  final _controller = StreamController<List<LogLine>>.broadcast();
  Timer? _timer;
  int _lastLength = 0;
  int _lineCount = 0;

  Stream<List<LogLine>> get stream => _controller.stream;

  void _start() {
    final file = File(path);
    if (file.existsSync()) {
      _lastLength = file.lengthSync();
      _lineCount = file.readAsStringSync().split('\n').length - 1;
    }

    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _poll());
    _controller.onCancel = dispose;
  }

  void _poll() {
    try {
      final file = File(path);
      if (!file.existsSync()) return;

      final currentLength = file.lengthSync();
      if (currentLength <= _lastLength) {
        if (currentLength < _lastLength) {
          // File was rotated/truncated — reset.
          _lastLength = 0;
          _lineCount = 0;
        }
        return;
      }

      final raf = file.openSync(mode: FileMode.read);
      try {
        raf.setPositionSync(_lastLength);
        final newBytes = raf.readSync(currentLength - _lastLength);
        _lastLength = currentLength;

        final newText = String.fromCharCodes(newBytes);
        final newLines = newText.split('\n');
        if (newLines.isNotEmpty && newLines.last.isEmpty) {
          newLines.removeLast();
        }

        if (newLines.isEmpty) return;

        final logLines = <LogLine>[];
        for (final line in newLines) {
          _lineCount++;
          logLines.add(LogLine(
            lineNumber: _lineCount,
            text: line,
            timestamp: LogReader._parseTimestamp(line),
            level: levelParser?.call(line) ?? LogLevel.unknown,
          ));
        }
        _controller.add(logLines);
      } finally {
        raf.closeSync();
      }
    } on FileSystemException {
      // File locked or gone — skip this tick.
    }
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
    _controller.close();
  }
}
