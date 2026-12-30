import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// Append-only local audit of support edits. Never stores passwords.
abstract final class EditAuditLog {
  static const fileName = 'console_edit_audit.jsonl';

  static Future<void> append({
    required String zaadPosDir,
    required Map<String, Object?> event,
  }) async {
    final dir = Directory(p.join(zaadPosDir, 'local'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final file = File(p.join(dir.path, fileName));
    await file.writeAsString(
      '${jsonEncode(event)}\n',
      mode: FileMode.append,
      flush: true,
    );
  }
}
