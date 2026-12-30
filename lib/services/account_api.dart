import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../app_config.dart';
import '../data/free_tier_limits.dart';
import 'account_data.dart';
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
    this.username,
    this.email,
    this.orgId,
    this.autoCreated = false,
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
        autoCreated: j['auto_created'] == true,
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

  /// Created automatically from a device that had no account.
  final bool autoCreated;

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

/// What the server says about the account created for this device.
class DeviceAccountStatus {
  const DeviceAccountStatus({
    required this.confirmed,
    required this.displayName,
    required this.username,
    this.tempCode,
  });

  factory DeviceAccountStatus.fromJson(Map<dynamic, dynamic> j) {
    final acc = (j['account'] is Map) ? j['account'] as Map : const {};
    return DeviceAccountStatus(
      confirmed: j['state'] == 'confirmed',
      displayName: (acc['display_name'] ?? '').toString(),
      username: (acc['username'] ?? '').toString(),
      tempCode: j['temp_code']?.toString(),
    );
  }

  /// True once the person has chosen their own username and password.
  final bool confirmed;
  final String displayName;
  final String username;

  /// The temporary login code, shown only to the device that owns the account.
  final String? tempCode;
}

/// Error with a message that is safe to show to the user.
class AccountApiException implements Exception {
  AccountApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  @override
  String toString() => message;
}

/// Where the worker lives (same rule for every platform, see app_config.dart).
String _apiBase() => aacWorkerBase();

/// Talks to `/api/auth/*` and `/api/admin/*` on the worker.
class AccountApi {
  AccountApi({Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              baseUrl: _apiBase(),
              // Long enough for a weak connection or a database waking up.
              connectTimeout: const Duration(seconds: 20),
              receiveTimeout: const Duration(seconds: 30),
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

  Options _opts() {
    final token = readAuthToken();
    return Options(headers: <String, dynamic>{
      ...webIdentityHeaders(),
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    });
  }

  Future<Map<dynamic, dynamic>> _send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? query,
    bool retried = false,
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
      // The first request after the server sits idle can fail while the database
      // wakes up. Reading is safe to repeat; a write might run twice, so no.
      if (!retried && method == 'GET' && (status == null || status >= 500)) {
        await Future<void>.delayed(const Duration(seconds: 1));
        return _send(method, path, query: query, retried: true);
      }
      // A wrong password on a sign-in call must not end the current session.
      const signInPaths = {
        '/api/auth/login',
        '/api/org/login',
        '/api/device/login',
      };
      if (status == 401 && !signInPaths.contains(path)) {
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
    final info = AccountInfo.fromJson(data['account'] as Map);
    FreeTierLimits.adminUnlocked = info.isAdmin;
    return info;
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

  /// Plan, free days and paid-until date, decided by the server.
  Future<Map<dynamic, dynamic>> plan() => _send('GET', '/api/auth/plan');

  /// The signed-in account, or null when signed out / token no longer valid.
  Future<AccountInfo?> me() async {
    if (!hasToken) return null;
    try {
      final data = await _send('GET', '/api/auth/me');
      final info = AccountInfo.fromJson(data['account'] as Map);
      FreeTierLimits.adminUnlocked = info.isAdmin;
      return info;
    } on AccountApiException catch (e) {
      if (e.statusCode == 401) {
        FreeTierLimits.adminUnlocked = false;
        return null;
      }
      rethrow;
    }
  }

  // Track a lightweight privacy-safe usage event (never blocks offline use,
  // never sends spoken text).
  Future<void> logEvent(String eventName, {Map<String, dynamic>? meta}) async {
    try {
      await _dio.post<dynamic>(
        '/api/events',
        data: {
          'event_name': eventName,
          if (meta != null) 'meta': meta,
        },
        options: _opts(),
      );
    } catch (_) {
      // Best-effort telemetry must never interrupt communication.
    }
  }

  /// Male Oromo / Tigrinya speech from the server (Addis AI). Null when it is
  /// unavailable, so the caller can fall back to the normal voice.
  Future<Uint8List?> maleVoice(String text, String language) async {
    try {
      final res = await _dio.post<List<int>>(
        '/api/device/tts',
        data: {'text': text, 'language': language},
        options: _opts().copyWith(responseType: ResponseType.bytes),
      );
      final data = res.data;
      if (res.statusCode == 200 && data != null && data.isNotEmpty) {
        return Uint8List.fromList(data);
      }
    } catch (_) {}
    return null;
  }

  void signOut() {
    FreeTierLimits.adminUnlocked = false;
    writeAuthToken(null);
    clearAccountReady();
  }

  Future<AccountInfo> updateName(String name) async {
    final data = await _send('POST', '/api/auth/profile',
        body: {'display_name': name});
    return AccountInfo.fromJson(data['account'] as Map);
  }

  Future<void> changePin(String oldPin, String newPin) async {
    // Other devices are signed out; this one gets a new session.
    _storeFull(await _send('POST', '/api/auth/change-pin',
        body: {'old_pin': oldPin, 'new_pin': newPin}));
  }

  // --- Devices using this PRO account ---

  Future<Map<dynamic, dynamic>> accountDevices() =>
      _send('GET', '/api/auth/devices');

  Future<Map<dynamic, dynamic>> removeAccountDevice(int id) =>
      _send('POST', '/api/auth/devices/$id/remove');

  /// Whether this installation was removed from its account. Works signed out.
  Future<Map<dynamic, dynamic>> deviceCheck() =>
      _send('POST', '/api/auth/device-check');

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
    String billingCycle = 'monthly',
  }) async =>
      _storeFull(await _send('POST', '/api/org/register', body: {
        'organization': organization,
        'admin': admin,
        'seats': seats,
        'billing_cycle': billingCycle,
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
    _storeFull(await _send('POST', '/api/org/change-password',
        body: {'old_password': oldPassword, 'new_password': newPassword}));
  }

  /// Generic authenticated calls used by the clinical portal and the Clinics
  /// section of the Admin portal. The server re-checks the role every time.
  Future<Map<dynamic, dynamic>> getJson(String path,
          {Map<String, dynamic>? query}) =>
      adminGet(path, query: query);

  Future<Map<dynamic, dynamic>> postJson(String path,
          [Map<String, dynamic> body = const {}]) =>
      _send('POST', path, body: body);

  // --- Devices without an account (automatic Individual Caregiver accounts) ---

  /// Asks the server about this device. The first time, it creates the
  /// caregiver account for it (keeping all existing data) and returns the
  /// default name, username and a temporary code. Returns null when offline or
  /// when the server does not recognise this installation.
  Future<DeviceAccountStatus?> deviceStatus() async {
    try {
      return DeviceAccountStatus.fromJson(
          await _send('POST', '/api/device/status'));
    } on AccountApiException {
      return null;
    }
  }

  /// Sets the person's own name, username and password, proving possession of
  /// the temporary code. Signs the person in on success.
  Future<AccountInfo> deviceConfirm({
    required String tempCode,
    required String displayName,
    required String username,
    required String phone,
    required String password,
  }) async =>
      _storeSession(await _send('POST', '/api/device/confirm', body: {
        'temp_code': tempCode,
        'display_name': displayName,
        'username': username,
        'phone': phone,
        'password': password,
      }));

  Future<AccountInfo> deviceLogin(String username, String password) async =>
      _storeSession(await _send('POST', '/api/device/login',
          body: {'username': username, 'password': password}));

  /// Device replacement or switching person: moves this installation onto the
  /// account's saved data. The caller should then [setWebUserId] and [reloadApp].
  Future<String> deviceRecover(String username, String password,
      {bool revokeOthers = false}) async {
    final data = await _send('POST', '/api/device/recover', body: {
      'username': username,
      'password': password,
      'revoke_others': revokeOthers,
    });
    _storeSession(data);
    return (data['owner_id'] ?? '').toString();
  }

  /// The device ID that holds the signed-in account's own data. When this
  /// browser's current data belongs to somebody else, the server moves the
  /// browser to the account's data.
  Future<String> useAccountData({String? prefer}) async {
    final data = await _send('POST', '/api/device/use-account', body: {
      if (prefer != null) 'prefer': prefer,
    });
    return (data['owner_id'] ?? '').toString();
  }

  /// A one-time code (valid 10 minutes) to link another device to this account.
  Future<String> deviceLinkCode() async =>
      ((await _send('POST', '/api/device/link-code'))['code'] ?? '').toString();

  /// Links this installation to an account using a code from another device.
  Future<String> deviceLink(String code) async {
    final data = await _send('POST', '/api/device/link', body: {'code': code});
    _storeSession(data);
    return (data['owner_id'] ?? '').toString();
  }

  /// Sends feedback to the app owner. The server decides who the sender is
  /// (the signed-in account, or this device's recognised installation).
  Future<void> sendFeedback({
    required String category,
    required String message,
    int? rating,
    String appVersion = '',
  }) async {
    await _send('POST', '/api/auth/feedback', body: {
      'category': category,
      'message': message,
      if (rating != null) 'rating': rating,
      if (appVersion.isNotEmpty) 'app_version': appVersion,
    });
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

/// Web: makes sure this browser uses the signed-in account's own data. Returns
/// false when another account's data may still be selected, so the caller must
/// not show it.
Future<bool> openWebAccountData(AccountApi api) async {
  if (!accountDataSwitchPending) return true;
  final id = signedInAccountId!;
  try {
    final owner = await api.useAccountData(prefer: savedOwnerFor(id));
    if (owner.isEmpty) return accountDataUnclaimed;
    if (owner != getWebUserId()) setWebUserId(owner);
    await saveOpenOwner(id, owner);
    return true;
  } on AccountApiException {
    return accountDataUnclaimed;
  }
}
