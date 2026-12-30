import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/security/edit_audit_log.dart';
import 'console_config.dart';
import 'console_session_cubit.dart';

class ConsoleEditState {
  const ConsoleEditState({
    this.unlocked = false,
    this.busy = false,
    this.username,
    this.error,
  });

  final bool unlocked;
  final bool busy;
  final String? username;
  final String? error;
}

class ConsoleEditCubit extends Cubit<ConsoleEditState> {
  ConsoleEditCubit({
    required this.config,
    required this.session,
  }) : super(const ConsoleEditState());

  final ConsoleConfig config;
  final ConsoleSessionCubit session;
  String? _token;

  bool get canOfferUnlock => config.allowEditMode && config.unlockVerifier != null;

  Future<bool> unlock({required String username, required String password}) async {
    final verifier = config.unlockVerifier;
    if (verifier == null) {
      emit(const ConsoleEditState(error: 'Support unlock is not configured.'));
      return false;
    }
    emit(const ConsoleEditState(busy: true));
    final result = await verifier.unlock(
      username: username.trim(),
      password: password,
      deviceId: config.deviceId,
      tenantId: config.tenantId,
      branchId: session.state.identity?.branchId,
    );
    if (!result.ok || result.token == null) {
      emit(ConsoleEditState(error: result.error ?? 'Support login failed.'));
      return false;
    }

    _token = result.token;
    await session.reopen(writable: true);
    if (session.state.db == null || session.state.db!.readOnly) {
      _token = null;
      emit(ConsoleEditState(
        error: session.state.error ?? 'Could not open the database for editing.',
      ));
      return false;
    }

    await _audit({
      'action': 'unlock',
      'username': result.username ?? username.trim(),
    });
    emit(ConsoleEditState(unlocked: true, username: result.username ?? username.trim()));
    return true;
  }

  Future<void> lock() async {
    if (state.unlocked) {
      await _audit({'action': 'lock', 'username': state.username});
    }
    _token = null;
    await session.reopen(writable: false);
    emit(const ConsoleEditState());
  }

  Future<void> recordChange({
    required String action,
    required String table,
    Map<String, Object?>? before,
    Map<String, Object?>? after,
    String? sql,
  }) {
    return _audit({
      'action': action,
      'username': state.username,
      'table': table,
      'before': before,
      'after': after,
      'sql': sql,
    });
  }

  Future<void> _audit(Map<String, Object?> event) async {
    final payload = {
      ...event,
      'at': DateTime.now().toIso8601String(),
      'device_id': config.deviceId,
      'tenant_id': config.tenantId,
      'branch_id': session.state.identity?.branchId,
      'db_path': session.state.db?.filePath,
    };
    final root = session.state.paths?.root ?? config.zaadPosDir;
    if (root != null) {
      try {
        await EditAuditLog.append(zaadPosDir: root, event: payload);
      } catch (_) {}
    }
    final token = _token;
    final verifier = config.unlockVerifier;
    if (token != null && verifier != null) {
      await verifier.reportAudit(token: token, event: payload);
    }
  }
}
