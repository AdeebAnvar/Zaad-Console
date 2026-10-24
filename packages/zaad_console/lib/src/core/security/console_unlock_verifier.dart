/// Verifies an edit-mode unlock code issued by support for a specific
/// device and challenge. Implementations are injected by the host or the
/// standalone runner; the console never holds a fixed password.
abstract interface class ConsoleUnlockVerifier {
  Future<bool> verify({
    required String deviceId,
    required String challenge,
    required String code,
  });
}
