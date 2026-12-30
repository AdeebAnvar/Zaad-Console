import 'dart:convert';

/// Turns a raw log line into a short support-readable sentence.
String readableLogLine(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return text;

  if (trimmed.startsWith('{')) {
    try {
      final map = jsonDecode(trimmed);
      if (map is Map) {
        final time = map['at'] ?? map['time'] ?? map['timestamp'] ?? map['ts'];
        final level = map['level'] ?? map['severity'];
        final event = map['event'] ?? map['channel'] ?? map['msg'] ?? map['message'];
        final detail = map['message'] ?? map['msg'] ?? map['error'] ?? map['body'];
        final extras = <String>[
          for (final key in const ['page', 'status', 'success', 'branch_id', 'force_full'])
            if (map[key] != null) '$key ${map[key]}',
        ];
        final parts = <String>[
          if (time != null) '$time',
          if (level != null) _levelLabel(level),
          if (event != null) '$event',
          if (detail != null && '$detail' != '$event') '$detail',
          ...extras,
        ];
        if (parts.isNotEmpty) return parts.join('  ·  ');
      }
    } catch (_) {}
  }

  final kv = _readableKeyValue(trimmed);
  if (kv != null) return kv;

  return text;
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

  final event = rest.split(RegExp(r'\s+')).firstWhere(
        (p) => !p.contains('='),
        orElse: () => pairs['event'] ?? pairs['channel'] ?? 'event',
      );
  final interesting = <String>[
    if (pairs['user'] != null) 'user ${pairs['user']}',
    if (pairs['branch'] != null) 'branch ${pairs['branch']}',
    if (pairs['logged_in'] != null) 'logged in ${pairs['logged_in']}',
    if (pairs['notify_channel'] != null) 'channel ${pairs['notify_channel']}',
    if (pairs['error'] != null) pairs['error']!,
  ];
  return [time, event, ...interesting].join('  ·  ');
}

String _levelLabel(Object level) {
  if (level is num) {
    if (level >= 50) return 'ERROR';
    if (level >= 40) return 'WARN';
    if (level >= 30) return 'INFO';
    return 'DEBUG';
  }
  return level.toString().toUpperCase();
}
