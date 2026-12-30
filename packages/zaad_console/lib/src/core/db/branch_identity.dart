import 'dart:io';

import 'package:path/path.dart' as p;

import 'pos_db.dart';
import 'zaad_tables.dart';

class BranchUser {
  const BranchUser({
    required this.id,
    required this.name,
    required this.usertype,
    this.role,
  });

  final int id;
  final String name;
  final String usertype;
  final String? role;
}

class BranchIdentity {
  const BranchIdentity({
    this.branchId,
    this.branchName,
    this.location,
    this.logoPath,
    this.logoUrl,
    this.sessionUserId,
    this.sessionUserName,
    this.sessionRole,
    this.users = const [],
  });

  final int? branchId;
  final String? branchName;
  final String? location;
  final String? logoPath;
  final String? logoUrl;
  final int? sessionUserId;
  final String? sessionUserName;
  final String? sessionRole;
  final List<BranchUser> users;

  static BranchIdentity load(PosDb db) {
    int? branchId;
    int? sessionUserId;
    String? sessionRole;

    if (db.tableExists(ZaadTables.sessions)) {
      final order = db.hasColumn(ZaadTables.sessions, 'id') ? ' ORDER BY id DESC' : '';
      final rows = db.selectRows('SELECT * FROM ${ZaadTables.sessions}$order LIMIT 1');
      if (rows.isNotEmpty) {
        final row = rows.first;
        branchId = _asInt(row[SessionsCols.branchId]);
        sessionUserId = _asInt(row['user_id']);
        sessionRole = row[SessionsCols.role]?.toString();
      }
    }

    String? branchName;
    String? location;
    String? logoPath;
    String? logoUrl;
    if (db.tableExists(ZaadTables.branches)) {
      final where = branchId == null ? '' : ' WHERE id = $branchId';
      final rows = db.selectRows('SELECT * FROM ${ZaadTables.branches}$where LIMIT 1');
      if (rows.isNotEmpty) {
        final row = rows.first;
        branchId ??= _asInt(row['id']);
        branchName = row['branch_name']?.toString();
        location = row['location']?.toString();
        logoUrl = _nonEmpty(row['image']?.toString());
        logoPath = _resolveLogoPath(
          db,
          localImage: row['local_image']?.toString(),
          branchId: branchId,
        );
      }
    }

    String? sessionUserName;
    final users = <BranchUser>[];
    if (db.tableExists(ZaadTables.users)) {
      final where = branchId == null ? '' : ' WHERE branch_id = $branchId';
      for (final row in db.selectRows(
        'SELECT id, name, usertype, role FROM ${ZaadTables.users}$where ORDER BY name',
      )) {
        final user = BranchUser(
          id: _asInt(row['id']) ?? 0,
          name: row['name']?.toString() ?? '',
          usertype: row['usertype']?.toString() ?? '',
          role: row['role']?.toString(),
        );
        users.add(user);
        if (sessionUserId != null && user.id == sessionUserId) {
          sessionUserName = user.name;
        }
      }
    }

    return BranchIdentity(
      branchId: branchId,
      branchName: branchName,
      location: location,
      logoPath: logoPath,
      logoUrl: logoUrl,
      sessionUserId: sessionUserId,
      sessionUserName: sessionUserName,
      sessionRole: sessionRole,
      users: users,
    );
  }

  static String? _resolveLogoPath(PosDb db, {String? localImage, int? branchId}) {
    final candidates = <String>[
      if (localImage != null && localImage.trim().isNotEmpty) localImage.trim(),
      if (db.zaadFolderPath != null) p.join(db.zaadFolderPath!, 'media', 'logo.png'),
      if (db.zaadFolderPath != null) p.join(db.zaadFolderPath!, 'media', 'branch_logo.png'),
    ];
    for (final path in candidates) {
      if (File(path).existsSync()) return path;
      if (db.zaadFolderPath != null) {
        final underMedia = p.join(db.zaadFolderPath!, 'media', p.basename(path));
        if (File(underMedia).existsSync()) return underMedia;
      }
    }
    final media = db.zaadFolderPath == null ? null : Directory(p.join(db.zaadFolderPath!, 'media'));
    if (media != null && media.existsSync() && branchId != null) {
      File? newest;
      for (final entity in media.listSync()) {
        if (entity is! File) continue;
        final name = p.basename(entity.path);
        if (name.startsWith('Branch_${branchId}_') || name.startsWith('hub_branch_${branchId}_')) {
          if (newest == null || entity.lastModifiedSync().isAfter(newest.lastModifiedSync())) {
            newest = entity;
          }
        }
      }
      if (newest != null) return newest.path;
    }
    return null;
  }

  static int? _asInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '');
  }

  static String? _nonEmpty(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }
}
