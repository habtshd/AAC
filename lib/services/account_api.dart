import 'package:dio/dio.dart';

import 'auth_token_store.dart';
import 'web_user_identity.dart';

/// A signed-in server account (phone + PIN). Roles are decided by the server.
class AccountInfo {
  const AccountInfo({
    required this.id,
    required this.phone,
    required this.role,
    required this.status,
    required this.displayName,
    required this.createdAt,
    this.lastLoginAt,
  });

  factory AccountInfo.fromJson(Map<dynamic, dynamic> j) => AccountInfo(
        id: (j['id'] ?? '').toString(),
        phone: (j['phone'] ?? '').toString(),
        role: (j['role'] ?? 'caregiver').toString(),
        status: (j['status'] ?? 'active').toString(),
        displayName: (j['display_name'] ?? '').toString(),
        createdAt: (j['created_at'] as num?)?.toInt() ?? 0,
        lastLoginAt: (j['last_login_at'] as num?)?.toInt(),
      );

  final String id;
  final String phone;
  final String role; // caregiver | clinical | admin
  final String status; // active | pending | suspended
  final String displayName;
  final int createdAt;
  final int? lastLoginAt;

  bool get isAdmin => role == 'admin' && status == 'active';
  bool get isPending => status == 'pending';
}

class AuditEntry {
  const AuditEntry({
    required this.at,
    required this.actorId,
    required this.action,
    required this.target,
    required this.detail,
  });

  factory AuditEntry.fromJson(Map<dynamic, dynamic> j) => AuditEntry(
        at: (j['at'] as num?)?.toInt() ?? 0,
        actorId: (j['actor_id'] ?? '').toString(),
        action: (j['action'] ?? '').toString(),
        target: (j['target'] ?? '').toString(),
        detail: (j['detail'] ?? '').toString(),
      );

  final int at;
  final String actorId;
  final String action;
  final String target;
  final String detail;
}

/// Error with a message that is safe to show to the user.
class AccountApiException implements Exception {
  AccountApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  @override
  String toString() => message;
}

/// Talks to `/api/auth/*` and `/api/admin/*` on the worker.
class AccountApi {
  AccountApi() : _dio = Dio(BaseOptions(
          connectTimeout: const Duration(seconds: 6),
          receiveTimeout: const Duration(seconds: 15),
        ));

  final Dio _dio;

  bool get hasToken => (readAuthToken() ?? '').isNotEmpty;

  Options _opts() {
    final token = readAuthToken();
    return Options(headers: <String, dynamic>{
      'X-AAC-User-Id': getWebUserId(),
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    });
  }

  Future<Map<dynamic, dynamic>> _send(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    try {
      final resp = await _dio.request<dynamic>(
        path,
        data: body,
        options: _opts().copyWith(method: method),
      );
      final data = resp.data;
      if (data is Map) return data;
      throw AccountApiException('Unexpected server response.');
    } on DioException catch (e) {
      final data = e.response?.data;
      final status = e.response?.statusCode;
      if (status == 401 && path != '/api/auth/login') {
        // Token expired, revoked, or account suspended.
        writeAuthToken(null);
      }
      if (data is Map && data['error'] is String) {
        throw AccountApiException(data['error'] as String, statusCode: status);
      }
      throw AccountApiException(
        'Could not reach the server. Check your connection and try again.',
        statusCode: status,
      );
    }
  }

  AccountInfo _storeSession(Map<dynamic, dynamic> data) {
    final token = data['token'];
    if (token is String && token.isNotEmpty) writeAuthToken(token);
    return AccountInfo.fromJson(data['account'] as Map);
  }

  Future<AccountInfo> register({
    required String phone,
    required String pin,
    required String displayName,
    required bool clinical,
    String adminCode = '',
  }) async =>
      _storeSession(await _send('POST', '/api/auth/register', body: {
        'phone': phone,
        'pin': pin,
        'display_name': displayName,
        'role': clinical ? 'clinical' : 'caregiver',
        if (adminCode.isNotEmpty) 'admin_code': adminCode,
      }));

  Future<AccountInfo> login(String phone, String pin) async =>
      _storeSession(await _send('POST', '/api/auth/login',
          body: {'phone': phone, 'pin': pin}));

  /// The signed-in account, or null when signed out / token no longer valid.
  Future<AccountInfo?> me() async {
    if (!hasToken) return null;
    try {
      final data = await _send('GET', '/api/auth/me');
      return AccountInfo.fromJson(data['account'] as Map);
    } on AccountApiException catch (e) {
      if (e.statusCode == 401) return null;
      rethrow;
    }
  }

  void signOut() => writeAuthToken(null);

  Future<AccountInfo> updateName(String name) async {
    final data = await _send('POST', '/api/auth/profile',
        body: {'display_name': name});
    return AccountInfo.fromJson(data['account'] as Map);
  }

  Future<void> changePin(String oldPin, String newPin) async {
    await _send('POST', '/api/auth/change-pin',
        body: {'old_pin': oldPin, 'new_pin': newPin});
  }

  // --- Admin ---

  Future<List<AccountInfo>> adminAccounts() async {
    final data = await _send('GET', '/api/admin/accounts');
    return [
      for (final a in (data['accounts'] as List? ?? const []))
        AccountInfo.fromJson(a as Map),
    ];
  }

  Future<AccountInfo> adminAction(String id, String action,
      {String? role}) async {
    final data = await _send('POST', '/api/admin/accounts/$id', body: {
      'action': action,
      if (role != null) 'role': role,
    });
    return AccountInfo.fromJson(data['account'] as Map);
  }

  Future<List<AuditEntry>> adminAudit() async {
    final data = await _send('GET', '/api/admin/audit');
    return [
      for (final e in (data['entries'] as List? ?? const []))
        AuditEntry.fromJson(e as Map),
    ];
  }

  Future<Map<dynamic, dynamic>> adminStats() => _send('GET', '/api/admin/stats');
}
