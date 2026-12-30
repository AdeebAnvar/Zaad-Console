import 'dart:convert';
import 'dart:io';

import 'console_unlock_verifier.dart';

/// Tenant backend unlock + audit client.
///
/// POST `{baseUrl}/api/v1/zaad-console/unlock`
/// POST `{baseUrl}/api/v1/zaad-console/audit`
class BackendSupportUnlockVerifier implements ConsoleUnlockVerifier {
  BackendSupportUnlockVerifier({required this.apiBaseUrl});

  final String apiBaseUrl;

  @override
  Future<bool> verify({
    required String deviceId,
    required String challenge,
    required String code,
  }) async {
    final result = await unlock(
      username: challenge,
      password: code,
      deviceId: deviceId,
    );
    return result.ok;
  }

  @override
  Future<ConsoleUnlockResult> unlock({
    required String username,
    required String password,
    required String deviceId,
    String? tenantId,
    int? branchId,
  }) async {
    try {
      final body = await _post('/api/v1/zaad-console/unlock', {
        'username': username,
        'password': password,
        'device_id': deviceId,
        'tenant_id': tenantId,
        'branch_id': branchId,
      });
      if (body['ok'] == true || body['success'] == true) {
        final token = (body['token'] ?? body['access_token'] ?? '').toString();
        if (token.isEmpty) {
          return ConsoleUnlockResult.failure('Backend unlock succeeded without a token.');
        }
        return ConsoleUnlockResult.success(
          username: (body['username'] ?? username).toString(),
          token: token,
          expiresAt: DateTime.tryParse('${body['expires_at'] ?? ''}'),
        );
      }
      return ConsoleUnlockResult.failure(
        (body['message'] ?? body['error'] ?? 'Support login failed.').toString(),
      );
    } catch (e) {
      return ConsoleUnlockResult.failure('Could not reach support login: $e');
    }
  }

  @override
  Future<void> reportAudit({
    required String token,
    required Map<String, Object?> event,
  }) async {
    try {
      await _post(
        '/api/v1/zaad-console/audit',
        event,
        token: token,
      );
    } catch (_) {
      // Local audit is the source of truth if the upload fails.
    }
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, Object?> payload, {
    String? token,
  }) async {
    final root = apiBaseUrl.endsWith('/')
        ? apiBaseUrl.substring(0, apiBaseUrl.length - 1)
        : apiBaseUrl;
    final client = HttpClient();
    try {
      final request = await client.postUrl(Uri.parse('$root$path'));
      request.headers.contentType = ContentType.json;
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      if (token != null && token.isNotEmpty) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      }
      request.add(utf8.encode(jsonEncode(payload)));
      final response = await request.close().timeout(const Duration(seconds: 20));
      final text = await utf8.decodeStream(response);
      if (text.trim().isEmpty) {
        if (response.statusCode >= 200 && response.statusCode < 300) {
          return {'ok': true};
        }
        throw HttpException('HTTP ${response.statusCode}', uri: request.uri);
      }
      final decoded = jsonDecode(text);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
      throw const FormatException('Support API did not return a JSON object.');
    } finally {
      client.close(force: true);
    }
  }
}
