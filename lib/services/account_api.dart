import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'auth_token_store.dart';
import 'device_identity.dart';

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
    this.username,
    this.email,
    this.orgId,
    this.credentialsConfirmed = true,
    this.accountType = '',
  });

  factory AccountInfo.fromJson(Map<dynamic, dynamic> j) => AccountInfo(
        id: (j['id'] ?? '').toString(),
        phone: (j['phone'] ?? '').toString(),
        role: (j['role'] ?? 'caregiver').toString(),
        status: (j['status'] ?? 'active').toString(),
        displayName: (j['display_name'] ?? '').toString(),
        createdAt: (j['created_at'] as num?)?.toInt() ?? 0,
        lastLoginAt: (j['last_login_at'] as num?)?.toInt(),
        username: j['username']?.toString(),
        email: j['email']?.toString(),
        orgId: j['org_id']?.toString(),
        credentialsConfirmed: j['credentials_confirmed'] != false,
        accountType: (j['account_type'] ?? '').toString(),
      );

  final String id;
  final String phone;
  final String role; // caregiver | clinical | admin | org_admin | org_caregiver
  final String status; // active | pending | suspended
  final String displayName;
  final int createdAt;
  final int? lastLoginAt;

  /// Clinical-organization accounts sign in with a username (no phone).
  final String? username;
  final String? email;
  final String? orgId;

  /// False while an account created automatically from a device still uses its
  /// temporary code. Sensitive operations wait until the user sets their own.
  final bool credentialsConfirmed;

  /// `individual_caregiver` for accounts that plain caregivers use.
  final String accountType;

  bool get isOrgAdmin => role == 'org_admin' && status == 'active';
  bool get isOrgCaregiver => role == 'org_caregiver';
  bool get isOrg => role == 'org_admin' || role == 'org_caregiver';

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
  AccountApiException(this.message, {this.statusCode, this.code});
  final String message;
  final int? statusCode;

  /// Machine-readable reason from the server (e.g. `device_conflict`).
  final String? code;
  @override
  String toString() => message;
}

/// Where the worker lives. Empty means "the page's own origin" (production).
/// Override with `--dart-define=AAC_API_BASE=https://...`.
const String _kApiBaseOverride = String.fromEnvironment('AAC_API_BASE');

/// The deployed worker, used only by debug builds running on localhost
/// (e.g. `flutter run -d chrome --web-port 6005`), which have no server of
/// their own. Accounts created there are real accounts on the live server.
const String _kLiveWorker = 'https://ethiopian-aac.habtshdelelew.workers.dev';

String _apiBase() {
  if (_kApiBaseOverride.isNotEmpty) return _kApiBaseOverride;
  final host = Uri.base.host;
  final isLocal = host == 'localhost' || host == '127.0.0.1';
  return (kDebugMode && isLocal) ? _kLiveWorker : '';
}

/// Talks to `/api/auth/*` and `/api/admin/*` on the worker.
class AccountApi {
  AccountApi({Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              baseUrl: _apiBase(),
              connectTimeout: const Duration(seconds: 6),
              receiveTimeout: const Duration(seconds: 15),
            ));

  final Dio _dio;

  /// Full URL of a synced media file (`/api/media/...`), or null if it is not one.
  String? mediaUrl(String? path) {
    if (path == null || path.isEmpty) return null;
    if (path.startsWith('http://') || path.startsWith('https://')) return path;
    if (path.startsWith('/api/media/')) return '${_apiBase()}$path';
    return null;
  }

  bool get hasToken => (readAuthToken() ?? '').isNotEmpty;

  Options _opts() => Options(headers: deviceHeaders());

  Future<Map<dynamic, dynamic>> _send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? query,
  }) async {
    try {
      final resp = await _dio.request<dynamic>(
        path,
        data: body,
        queryParameters: query,
        options: _opts().copyWith(method: method),
      );
      final data = resp.data;
      if (data is Map) return data;
      throw AccountApiException('Unexpected server response.');
    } on DioException catch (e) {
      final data = e.response?.data;
      final status = e.response?.statusCode;
      if (status == 401 &&
          path != '/api/auth/login' &&
          !path.startsWith('/api/device/')) {
        // Token expired, revoked, or account suspended.
        writeAuthToken(null);
      }
      if (data is Map && data['error'] is String) {
        throw AccountApiException(data['error'] as String,
            statusCode: status,
            code: data['code'] is String ? data['code'] as String : null);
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

  // --- No-account devices -> caregiver accounts ---

  /// Tells the server this installation is here. The first time, a device that
  /// has no account gets one; the answer carries the first-access details.
  Future<Map<dynamic, dynamic>> claimDevice() =>
      _send('POST', '/api/device/claim');

  /// Sets the user's own name, username and password in place of the
  /// temporary code. Signs the account in.
  Future<AccountInfo> confirmCredentials({
    required String tempCode,
    required String displayName,
    required String username,
    required String newPassword,
  }) async =>
      _storeSession(await _send('POST', '/api/device/confirm', body: {
        'temp_code': tempCode,
        'display_name': displayName,
        'username': username,
        'new_password': newPassword,
      }));

  /// Sign in with the username and password (or temporary code) of an account.
  Future<AccountInfo> loginWithUsername(String username, String password) async =>
      _storeSession(await _send('POST', '/api/auth/login',
          body: {'username': username, 'pin': password}));

  /// Makes this device use the signed-in account's words and images.
  Future<Map<dynamic, dynamic>> linkThisDevice() =>
      _send('POST', '/api/device/link');

  Future<AccountInfo> updateProfile({
    required String name,
    String? username,
    String? currentPassword,
  }) async {
    final data = await _send('POST', '/api/auth/profile', body: {
      'display_name': name,
      if (username != null) 'username': username,
      if (currentPassword != null) 'current_password': currentPassword,
    });
    return AccountInfo.fromJson(data['account'] as Map);
  }

  // --- Clinical organizations ---

  Map<dynamic, dynamic> _storeFull(Map<dynamic, dynamic> data) {
    final token = data['token'];
    if (token is String && token.isNotEmpty) writeAuthToken(token);
    return data;
  }

  /// Public price list for clinics (price per seat, limits, payment info).
  Future<Map<dynamic, dynamic>> orgPlans() => _send('GET', '/api/org/plans');

  /// Registers an organization and its Clinical Admin. The server decides the
  /// price, status and role; the response carries the new session.
  Future<Map<dynamic, dynamic>> registerOrg({
    required Map<String, String> organization,
    required Map<String, String> admin,
    required int seats,
  }) async =>
      _storeFull(await _send('POST', '/api/org/register', body: {
        'organization': organization,
        'admin': admin,
        'seats': seats,
      }));

  /// Clinical sign-in. [asAdmin] picks the role the person chose on screen.
  Future<Map<dynamic, dynamic>> orgLogin(String identifier, String password,
          {required bool asAdmin}) async =>
      _storeFull(await _send('POST', '/api/org/login', body: {
        'identifier': identifier,
        'password': password,
        'as': asAdmin ? 'admin' : 'caregiver',
      }));

  /// First sign-in of a clinical caregiver with a one-time access code.
  Future<Map<dynamic, dynamic>> activateCaregiver({
    required String fullName,
    required String username,
    required String code,
    required String password,
  }) async =>
      _storeFull(await _send('POST', '/api/org/caregiver/activate', body: {
        'full_name': fullName,
        'username': username,
        'code': code,
        'password': password,
      }));

  /// Sets a new password with the one-time reset code from the Clinical Admin.
  Future<void> recoverCaregiver({
    required String username,
    required String code,
    required String password,
  }) async {
    await _send('POST', '/api/org/caregiver/recover',
        body: {'username': username, 'code': code, 'password': password});
  }

  Future<Map<dynamic, dynamic>> orgMe() => _send('GET', '/api/org/me');

  Future<void> changeOrgPassword(String oldPassword, String newPassword) async {
    await _send('POST', '/api/org/change-password',
        body: {'old_password': oldPassword, 'new_password': newPassword});
  }

  /// Generic authenticated calls used by the clinical portal and the Clinics
  /// section of the Admin portal. The server re-checks the role every time.
  Future<Map<dynamic, dynamic>> getJson(String path,
          {Map<String, dynamic>? query}) =>
      adminGet(path, query: query);

  Future<Map<dynamic, dynamic>> postJson(String path,
          [Map<String, dynamic> body = const {}]) =>
      _send('POST', path, body: body);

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

  /// Admin portal reads (`/api/admin/*`). The server re-checks the admin role
  /// on every call; empty query values are dropped.
  Future<Map<dynamic, dynamic>> adminGet(String path,
          {Map<String, dynamic>? query}) =>
      _send('GET', path, query: {
        for (final e in (query ?? const <String, dynamic>{}).entries)
          if (e.value != null && e.value.toString().isNotEmpty) e.key: e.value,
      });

  Future<Map<dynamic, dynamic>> adminPost(
          String path, Map<String, dynamic> body) =>
      _send('POST', path, body: body);
}
