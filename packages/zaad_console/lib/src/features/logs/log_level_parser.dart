import 'dart:convert';

/// Severity levels for log lines, ordered from most to least severe.
enum LogLevel {
  error,
  warn,
  info,
  debug,
  unknown;

  bool get isError => this == LogLevel.error;
  bool get isWarn => this == LogLevel.warn;

  /// Returns true if this level is at or above [threshold].
  bool isAtLeast(LogLevel threshold) => index <= threshold.index;
}

/// Filter presets for the log viewer UI.
enum LogLevelFilter {
  all('All'),
  warningsAndAbove('Warnings & above'),
  errorsOnly('Errors only');

  const LogLevelFilter(this.label);
  final String label;

  bool accepts(LogLevel level) {
    switch (this) {
      case LogLevelFilter.all:
        return true;
      case LogLevelFilter.warningsAndAbove:
        return level == LogLevel.error || level == LogLevel.warn;
      case LogLevelFilter.errorsOnly:
        return level == LogLevel.error;
    }
  }
}

/// Detects log level from a single line of text.
///
/// Supports:
/// - Structured JSON logs (app.log) with a "level" field
/// - Pattern-based detection for hub-node.log error signatures
/// - Generic keyword-based level detection for other logs
abstract final class LogLevelParser {
  /// Known error signatures in hub-node.log (unstructured Node.js logs).
  /// These patterns fire even without a formal level field.
  static final _hubNodeErrorPatterns = [
    RegExp(r'uncaught\s*exception', caseSensitive: false),
    RegExp(r'unhandled\s*rejection', caseSensitive: false),
    RegExp(r'EBUSY', caseSensitive: false),
    RegExp(r'ERR_OUT_OF_RANGE', caseSensitive: false),
    RegExp(r'ENOENT', caseSensitive: false),
    RegExp(r'EACCES', caseSensitive: false),
    RegExp(r'EPERM', caseSensitive: false),
    RegExp(r'Cannot\s+find\s+module', caseSensitive: false),
    RegExp(r'MODULE_NOT_FOUND', caseSensitive: false),
    RegExp(r'Error:\s', caseSensitive: true),
    RegExp(r'TypeError:', caseSensitive: true),
    RegExp(r'RangeError:', caseSensitive: true),
    RegExp(r'ReferenceError:', caseSensitive: true),
    RegExp(r'SyntaxError:', caseSensitive: true),
    RegExp(r'FATAL\s+ERROR', caseSensitive: false),
    RegExp(r'out\s+of\s+memory', caseSensitive: false),
    RegExp(r'heap\s+out\s+of', caseSensitive: false),
    RegExp(r'SQLITE_BUSY', caseSensitive: false),
    RegExp(r'SQLITE_LOCKED', caseSensitive: false),
    RegExp(r'segmentation\s+fault', caseSensitive: false),
    RegExp(r'process\s+exited\s+with\s+code\s+[^0]', caseSensitive: false),
  ];

  /// Warning signatures for hub-node.log.
  static final _hubNodeWarnPatterns = [
    RegExp(r'\bwarn(?:ing)?\b', caseSensitive: false),
    RegExp(r'deprecated', caseSensitive: false),
    RegExp(r'retry', caseSensitive: false),
    RegExp(r'timeout', caseSensitive: false),
  ];

  /// POS `app.log` is plain text (`timestamp [tag] message`), not JSON.
  /// These signatures catch the failures that never contain the word ERROR.
  static final _posErrorPatterns = [
    RegExp(r'Exception\b'),
    RegExp(r'\bfailed\b', caseSensitive: false),
    RegExp(r'\btimeout\b', caseSensitive: false),
    RegExp(r'timed out', caseSensitive: false),
    RegExp(r'\bcorrupt\b', caseSensitive: false),
    RegExp(r'\brefused\b', caseSensitive: false),
    RegExp(r'\bunreachable\b', caseSensitive: false),
    RegExp(r'reverb drop', caseSensitive: false),
    RegExp(r'FlutterError'),
    RegExp(r'HTTP status code:\s*[45]\d\d', caseSensitive: false),
    RegExp(r'\bstatus code:\s*[45]\d\d', caseSensitive: false),
    RegExp(r'\b502\b'),
    RegExp(r'OS Error', caseSensitive: false),
  ];

  static final _posWarnPatterns = [
    RegExp(r'\bretry\b', caseSensitive: false),
    RegExp(r'\bskipped?\b', caseSensitive: false),
    RegExp(r'\bdropped\b', caseSensitive: false),
  ];

  /// Structured JSON level field patterns (for app.log).
  static final _jsonLevelRegex = RegExp(r'"level"\s*:\s*"([^"]+)"');

  /// Generic level prefix patterns: [ERROR], [WARN], ERROR:, etc.
  static final _genericLevelPatterns = [
    (RegExp(r'\b(?:ERROR|SEVERE|FATAL|CRITICAL)\b', caseSensitive: false), LogLevel.error),
    (RegExp(r'\b(?:WARN(?:ING)?|CAUTION)\b', caseSensitive: false), LogLevel.warn),
    (RegExp(r'\b(?:INFO|NOTICE)\b', caseSensitive: false), LogLevel.info),
    (RegExp(r'\b(?:DEBUG|TRACE|FINE|FINER|FINEST)\b', caseSensitive: false), LogLevel.debug),
  ];

  /// Parse a line from a structured JSON log (app.log format).
  ///
  /// Expected format: `{"timestamp":"...","level":"INFO","logger":"...","message":"...",...}`
  static LogLevel parseStructured(String line) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) return LogLevel.unknown;

    // Fast path: try regex extraction of level field first (avoids full JSON parse)
    final match = _jsonLevelRegex.firstMatch(trimmed);
    if (match != null) {
      return _levelFromString(match.group(1)!);
    }

    // Fallback: attempt full JSON parse for nested or unusual structures
    if (trimmed.startsWith('{')) {
      try {
        final map = jsonDecode(trimmed) as Map<String, dynamic>;
        final level = map['level'] ?? map['severity'] ?? map['lvl'];
        if (level is String) return _levelFromString(level);
      } on FormatException {
        // Not valid JSON — fall through to generic detection
      }
    }

    return parsePosAppLog(trimmed);
  }

  /// Parse a plain-text POS frontend line, then fall back to generic keywords.
  static LogLevel parsePosAppLog(String line) {
    if (line.trim().isEmpty) return LogLevel.unknown;

    for (final pattern in _posErrorPatterns) {
      if (pattern.hasMatch(line)) return LogLevel.error;
    }
    for (final pattern in _posWarnPatterns) {
      if (pattern.hasMatch(line)) return LogLevel.warn;
    }
    return parseGeneric(line);
  }

  /// Parse a line from hub-node.log using pattern-based error detection.
  static LogLevel parseHubNode(String line) {
    if (line.trim().isEmpty) return LogLevel.unknown;

    for (final pattern in _hubNodeErrorPatterns) {
      if (pattern.hasMatch(line)) return LogLevel.error;
    }

    for (final pattern in _hubNodeWarnPatterns) {
      if (pattern.hasMatch(line)) return LogLevel.warn;
    }

    return LogLevel.info;
  }

  /// Generic level detection by keyword — used for day_closing_reconcile.log
  /// and as fallback for other log formats.
  static LogLevel parseGeneric(String line) {
    if (line.trim().isEmpty) return LogLevel.unknown;

    for (final (pattern, level) in _genericLevelPatterns) {
      if (pattern.hasMatch(line)) return level;
    }

    for (final pattern in _posErrorPatterns) {
      if (pattern.hasMatch(line)) return LogLevel.error;
    }
    for (final pattern in _posWarnPatterns) {
      if (pattern.hasMatch(line)) return LogLevel.warn;
    }

    return LogLevel.info;
  }

  /// Determines the appropriate parser based on the log file name.
  static LogLevel Function(String line) parserForFile(String fileName) {
    final lower = fileName.toLowerCase();
    if (lower == 'app.log' || lower == 'flutter_app.log') {
      return parseStructured;
    }
    if (lower.contains('hub-node') || lower.contains('hub_node')) {
      return parseHubNode;
    }
    return parseGeneric;
  }

  static LogLevel _levelFromString(String s) {
    switch (s.toUpperCase()) {
      case 'ERROR':
      case 'SEVERE':
      case 'FATAL':
      case 'CRITICAL':
        return LogLevel.error;
      case 'WARN':
      case 'WARNING':
        return LogLevel.warn;
      case 'INFO':
      case 'NOTICE':
        return LogLevel.info;
      case 'DEBUG':
      case 'TRACE':
      case 'FINE':
      case 'FINER':
      case 'FINEST':
        return LogLevel.debug;
      default:
        return LogLevel.unknown;
    }
  }
}
