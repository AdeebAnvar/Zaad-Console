/// Result of a support unlock attempt against the tenant backend.
class ConsoleUnlockResult {
  const ConsoleUnlockResult({
    required this.ok,
    this.username,
    this.token,
    this.expiresAt,
    this.error,
  });

  final bool ok;
  final String? username;
  final String? token;
  final DateTime? expiresAt;
  final String? error;

  factory ConsoleUnlockResult.success({
    required String username,
    required String token,
    DateTime? expiresAt,
  }) =>
      ConsoleUnlockResult(
        ok: true,
        username: username,
        token: token,
        expiresAt: expiresAt,
      );

  factory ConsoleUnlockResult.failure(String error) =>
      ConsoleUnlockResult(ok: false, error: error);
}

/// Verifies support credentials for edit mode. Implementations talk to the
/// tenant backend; the console never holds a fixed password.
abstract interface class ConsoleUnlockVerifier {
  Future<bool> verify({
    required String deviceId,
    required String challenge,
    required String code,
  });

  Future<ConsoleUnlockResult> unlock({
    required String username,
    required String password,
    required String deviceId,
    String? tenantId,
    int? branchId,
  });

  Future<void> reportAudit({
    required String token,
    required Map<String, Object?> event,
  });
}
