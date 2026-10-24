import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Resolves paths from [FilePicker] across desktop and mobile (content URIs, streams).
abstract final class PickedFileResolver {
  static Future<String?> pickDatabaseFilePath({
    String dialogTitle = 'Select pos.sqlite',
  }) async {
    final result = await FilePicker.platform.pickFiles(
      dialogTitle: dialogTitle,
      type: FileType.custom,
      allowedExtensions: const ['sqlite', 'db'],
      allowMultiple: false,
      withData: false,
      withReadStream: true,
    );
    if (result == null || result.files.isEmpty) return null;
    return materializeFile(result.files.single);
  }

  static Future<String?> pickFolderPath({
    String dialogTitle = 'Select ZaadPOS folder',
  }) async {
    return FilePicker.platform.getDirectoryPath(dialogTitle: dialogTitle);
  }

  /// Returns a readable filesystem path for [file], copying to app temp when needed.
  static Future<String?> materializeFile(PlatformFile file) async {
    final direct = file.path;
    if (direct != null && direct.isNotEmpty) {
      final entity = FileSystemEntity.typeSync(direct);
      if (entity == FileSystemEntityType.file) return p.normalize(direct);
    }

    final tempDir = await getTemporaryDirectory();
    final safeName = _safeFileName(file.name.isNotEmpty ? file.name : 'pos.sqlite');
    final destPath = p.join(tempDir.path, 'zaad_doctor_$safeName');
    final dest = File(destPath);

    if (file.bytes != null) {
      await dest.writeAsBytes(file.bytes!, flush: true);
      return dest.path;
    }

    final stream = file.readStream;
    if (stream != null) {
      final sink = dest.openWrite();
      try {
        await stream.pipe(sink);
      } finally {
        await sink.close();
      }
      return dest.path;
    }

    if (kDebugMode) {
      debugPrint('PickedFileResolver: no path, bytes, or stream for ${file.name}');
    }
    return null;
  }

  static String _safeFileName(String name) {
    final base = p.basename(name);
    return base.replaceAll(RegExp(r'[^\w.\-]'), '_');
  }
}
