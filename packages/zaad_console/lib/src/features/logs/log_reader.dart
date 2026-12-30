import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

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
    String? fileName,
  }) {
    final parser = levelParser ??
        (fileName == null ? null : LogLevelParser.parserForFile(fileName));
    final file = File(path);
    final raf = file.openSync(mode: FileMode.read);
    try {
      final length = raf.lengthSync();
      if (length == 0) {
        return const LogReadResult(lines: [], totalLines: 0);
      }

      final cap = maxLines.clamp(1, maxReadLines);
      if (fromEnd) {
        return _readTail(raf, length, cap, parser);
      }

      final rawLines = _splitLines(utf8.decode(raf.readSync(length), allowMalformed: true));
      final totalLines = rawLines.length;
      final truncated = totalLines > cap;
      final selected = truncated ? rawLines.sublist(0, cap) : rawLines;
      return LogReadResult(
        lines: _toLogLines(selected, startLineNumber: 1, parser: parser),
        totalLines: totalLines,
        truncated: truncated,
      );
    } finally {
      raf.closeSync();
    }
  }

  static LogReadResult _readTail(
    RandomAccessFile raf,
    int length,
    int cap,
    LogLevel Function(String)? parser,
  ) {
    const chunkSize = 64 * 1024;
    final chunks = <List<int>>[];
    var position = length;
    var newlineCount = 0;

    while (position > 0 && newlineCount <= cap) {
      final start = math.max(0, position - chunkSize);
      raf.setPositionSync(start);
      final chunk = raf.readSync(position - start);
      chunks.add(chunk);
      newlineCount += _countNewlines(chunk);
      position = start;
    }

    final tailBytes = _joinChunks(chunks.reversed);
    final tailLines = _splitLines(utf8.decode(tailBytes, allowMalformed: true));
    final truncated = position > 0 || tailLines.length > cap;
    final selected = tailLines.length > cap ? tailLines.sublist(tailLines.length - cap) : tailLines;
    final totalLines = position == 0 ? tailLines.length : _countLines(raf, length);
    final startLineNumber = math.max(1, totalLines - selected.length + 1);

    return LogReadResult(
      lines: _toLogLines(selected, startLineNumber: startLineNumber, parser: parser),
      totalLines: totalLines,
      truncated: truncated && totalLines > selected.length,
    );
  }

  static int _countLines(RandomAccessFile raf, int length) {
    const chunkSize = 64 * 1024;
    var position = 0;
    var lines = 0;
    var lastByte = 0;
    raf.setPositionSync(0);
    while (position < length) {
      final chunk = raf.readSync(math.min(chunkSize, length - position));
      if (chunk.isEmpty) break;
      lines += _countNewlines(chunk);
      lastByte = chunk.last;
      position += chunk.length;
    }
    if (length > 0 && lastByte != 10) lines += 1;
    return lines;
  }

  static int _countNewlines(List<int> bytes) {
    var count = 0;
    for (final byte in bytes) {
      if (byte == 10) count++;
    }
    return count;
  }

  static Uint8List _joinChunks(Iterable<List<int>> chunks) {
    final builder = BytesBuilder(copy: false);
    for (final chunk in chunks) {
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  static List<String> _splitLines(String content) {
    final rawLines = content.split('\n');
    if (rawLines.isNotEmpty && rawLines.last.isEmpty) {
      rawLines.removeLast();
    }
    return [
      for (final line in rawLines) line.endsWith('\r') ? line.substring(0, line.length - 1) : line,
    ];
  }

  static List<LogLine> _toLogLines(
    List<String> selected, {
    required int startLineNumber,
    required LogLevel Function(String)? parser,
  }) {
    return [
      for (var i = 0; i < selected.length; i++)
        LogLine(
          lineNumber: startLineNumber + i,
          text: selected[i],
          timestamp: _parseTimestamp(selected[i]),
          level: parser?.call(selected[i]) ?? LogLevel.unknown,
        ),
    ];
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
    String? fileName,
  }) {
    final parser = levelParser ??
        (fileName == null ? null : LogLevelParser.parserForFile(fileName));
    final file = File(path);
    final rawLines = file.readAsLinesSync();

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
        level: parser?.call(line) ?? LogLevel.unknown,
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
      final raf = file.openSync(mode: FileMode.read);
      try {
        _lineCount = LogReader._countLines(raf, _lastLength);
      } finally {
        raf.closeSync();
      }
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
