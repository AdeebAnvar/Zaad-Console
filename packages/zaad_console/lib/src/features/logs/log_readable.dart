import 'dart:convert';

import 'log_level_parser.dart';
import 'log_reader.dart';

/// Text shown for one log line in the viewer.
///
/// Ordinary lines use a support-readable definition. Exception lines keep the
/// exact original text so the failure can be diagnosed from the log.
String displayLogLine(LogLine line) {
  if (isExceptionLogLine(line.text, level: line.level)) {
    return line.text;
  }
  return readableLogLine(line.text);
}

/// True when a line is an exception, crash, stack frame, or failure record.
bool isExceptionLogLine(String text, {LogLevel level = LogLevel.unknown}) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return false;
  if (level == LogLevel.error) return true;
  if (_isStackFrame(trimmed)) return true;

  if (trimmed.startsWith('{')) {
    try {
      final map = jsonDecode(trimmed);
      if (map is Map) {
        if (_jsonLooksLikeException(map)) return true;
      }
    } catch (_) {}
  }

  return _exceptionText.hasMatch(trimmed);
}

/// Turns a raw log line into a short support-readable sentence.
String readableLogLine(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return text;

  if (trimmed.startsWith('{')) {
    try {
      final map = jsonDecode(trimmed);
      if (map is Map) {
        return _readableJson(map) ?? text;
      }
    } catch (_) {}
  }

  final kv = _readableKeyValue(trimmed);
  if (kv != null) return kv;

  final tagged = _readableTagged(trimmed);
  if (tagged != null) return tagged;

  return text;
}

String? _readableJson(Map map) {
  final time = map['at'] ?? map['time'] ?? map['timestamp'] ?? map['ts'];
  final level = map['level'] ?? map['severity'];
  final event = map['event'] ?? map['channel'] ?? map['msg'] ?? map['message'];
  final definition = event == null ? null : _eventDefinition('$event');
  final detail = map['message'] ?? map['msg'] ?? map['error'] ?? map['body'] ?? map['reason'];
  final extras = <String>[
    for (final key in const [
      'page',
      'status',
      'success',
      'branch_id',
      'force_full',
      'section',
      'type',
      'uuid',
    ])
      if (map[key] != null) '$key ${map[key]}',
  ];
  final parts = <String>[
    if (time != null) '$time',
    if (level != null) _levelLabel(level),
    ?definition,
    if (event != null && definition != '$event') '$event',
    if (detail != null && '$detail' != '$event' && '$detail' != definition) '$detail',
    ...extras,
  ];
  if (parts.isEmpty) return null;
  return parts.join('  ·  ');
}

String? _readableKeyValue(String line) {
  final match = RegExp(r'^(\d{4}-\d{2}-\d{2}T[0-9:.]+)\s+(.*)$').firstMatch(line);
  if (match == null) return null;
  final time = match.group(1)!;
  final rest = match.group(2)!;
  if (!rest.contains('=')) return null;

  final pairs = <String, String>{};
  for (final part in rest.split(RegExp(r'\s+'))) {
    final idx = part.indexOf('=');
    if (idx <= 0) continue;
    pairs[part.substring(0, idx)] = part.substring(idx + 1);
  }
  if (pairs.isEmpty) return null;

  final tokens = rest.split(RegExp(r'\s+'));
  String? tag;
  for (final token in tokens) {
    if (token.startsWith('[') && token.endsWith(']')) {
      tag = token;
      break;
    }
  }
  final event = tokens.firstWhere(
        (p) => !p.contains('=') && !(p.startsWith('[') && p.endsWith(']')) && !p.startsWith('{'),
        orElse: () => pairs['event'] ?? pairs['channel'] ?? tag ?? 'event',
      );
  final definition = _eventDefinition(event);
  final interesting = <String>[
    if (pairs['user'] != null) 'user ${pairs['user']}',
    if (pairs['branch'] != null) 'branch ${pairs['branch']}',
    if (pairs['logged_in'] != null) 'logged in ${pairs['logged_in']}',
    if (pairs['notify_channel'] != null) 'channel ${pairs['notify_channel']}',
    if (pairs['error'] != null) pairs['error']!,
  ];
  return [
    time,
    if (tag != null) tag.substring(1, tag.length - 1),
    definition,
    if (definition != event) event,
    ...interesting,
  ].join('  ·  ');
}

String? _readableTagged(String line) {
  final match = RegExp(
    r'^(\d{4}-\d{2}-\d{2}T[0-9:.]+)\s+(?:\[([^\]]+)\]\s+)?(.+)$',
  ).firstMatch(line);
  if (match == null) return null;
  final time = match.group(1)!;
  final tag = match.group(2);
  final rest = match.group(3)!.trim();
  if (rest.isEmpty) return null;

  final payloadAt = rest.indexOf('{');
  final head = (payloadAt == -1 ? rest : rest.substring(0, payloadAt)).trim();
  final payload = payloadAt == -1 ? null : rest.substring(payloadAt).trim();
  final definition = _eventDefinition(head.isEmpty ? (tag ?? rest) : head);
  final parts = <String>[
    time,
    ?tag,
    definition,
    if (definition != head && head.isNotEmpty) head,
    if (payload != null && payload.isNotEmpty) payload,
  ];
  return parts.join('  ·  ');
}

String _eventDefinition(String event) {
  final key = event.trim().toLowerCase();
  return _eventDefinitions[key] ?? event;
}

const _eventDefinitions = <String, String>{
  'pos started': 'POS application started',
  'pull_start': 'Cloud pull started',
  'pull_page': 'Cloud pull page fetched',
  'pull_ok': 'Cloud pull succeeded',
  'push_record_failed': 'Cloud push record failed',
  'push_dio_error': 'Cloud push network error',
  'ticket_total_fallback': 'Ticket total fallback used',
  'apply': 'Notification profile applied',
  'reverb connect': 'Notification websocket connecting',
  'reverb state connecting': 'Notification websocket connecting',
  'reverb state connected': 'Notification websocket connected',
  'reverb state subscribed': 'Notification channel subscribed',
  'reverb state reconnecting': 'Notification websocket reconnecting',
  'reverb state idle': 'Notification websocket idle',
  'reverb drop': 'Notification websocket dropped',
  'reverb subscribe': 'Notification channel subscribe requested',
  'reverb in': 'Notification websocket message received',
  'channel auth ok': 'Notification channel authentication succeeded',
  'api notifications': 'Notification list fetched from the server',
};

bool _jsonLooksLikeException(Map map) {
  final event = '${map['event'] ?? map['channel'] ?? ''}'.toLowerCase();
  if (event.contains('error') || event.contains('fail') || event.contains('exception')) {
    return true;
  }
  final level = '${map['level'] ?? map['severity'] ?? ''}'.toLowerCase();
  if (level == 'error' || level == 'severe' || level == 'fatal' || level == 'critical') {
    return true;
  }
  for (final key in const ['error', 'exception', 'stack', 'stackTrace', 'stack_trace']) {
    final value = map[key];
    if (value != null && '$value'.trim().isNotEmpty && '$value' != 'null') return true;
  }
  final message = '${map['message'] ?? map['msg'] ?? map['reason'] ?? map['body'] ?? ''}';
  return _exceptionText.hasMatch(message);
}

bool _isStackFrame(String line) {
  return line.startsWith('at ') ||
      line.startsWith('Caused by:') ||
      RegExp(r'^#\d+\s').hasMatch(line);
}

final _exceptionText = RegExp(
  r'(Exception|Error:|TypeError|RangeError|ReferenceError|SyntaxError|'
  r'uncaught|unhandled rejection|stack trace|errno\s*=)',
  caseSensitive: false,
);

String _levelLabel(Object level) {
  if (level is num) {
    if (level >= 50) return 'ERROR';
    if (level >= 40) return 'WARN';
    if (level >= 30) return 'INFO';
    return 'DEBUG';
  }
  return level.toString().toUpperCase();
}
