import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../app_config.dart';
import '../data/repository.dart';
import 'auth_security.dart';
import 'device_info_service.dart';
import 'trial_service.dart';

/// Thrown when sign-in fails because the PIN/password does not match.
class AuthInvalidCredentialsException implements Exception {
  const AuthInvalidCredentialsException([this.message = 'Invalid PIN or password.']);
  final String message;
  @override
  String toString() => message;
}

/// Thrown when an existing legacy account has no PIN/password set yet.
class AuthPinNotSetException implements Exception {
  const AuthPinNotSetException([this.message = 'No PIN/password set for this account.']);
  final String message;
  @override
  String toString() => message;
}

enum AuthSignInStatus {
  success,
  invalidCredentials,
  notFound,
  pinNotSet,
  networkError,
}

class AuthSignInResult {
  const AuthSignInResult._({
    required this.status,
    this.trialState,
    this.isOffline = false,
    this.errorDetail,
  });

  factory AuthSignInResult.success(TrialState state, {bool isOffline = false}) =>
      AuthSignInResult._(
        status: AuthSignInStatus.success,
        trialState: state,
        isOffline: isOffline,
      );

  factory AuthSignInResult.invalidCredentials() =>
      const AuthSignInResult._(status: AuthSignInStatus.invalidCredentials);

  factory AuthSignInResult.notFound() =>
      const AuthSignInResult._(status: AuthSignInStatus.notFound);

  factory AuthSignInResult.pinNotSet() =>
      const AuthSignInResult._(status: AuthSignInStatus.pinNotSet);

  factory AuthSignInResult.networkError([String? detail]) => AuthSignInResult._(
        status: AuthSignInStatus.networkError,
        errorDetail: detail,
      );

  final AuthSignInStatus status;
  final TrialState? trialState;
  final bool isOffline;
  final String? errorDetail;
  bool get isSuccess => status == AuthSignInStatus.success;
}

/// Represents the registration and trial record stored in the remote Neon database.
class ServerRegistrationRecord {
  const ServerRegistrationRecord({
    required this.name,
    required this.phone,
    required this.agreedAt,
    required this.startDate,
    required this.endDate,
    required this.serverNow,
    this.pinHash,
    this.lastDeviceId,
    this.lastDeviceName,
    this.lastPlatform,
    this.daysUsed = 0,
    this.daysRemaining = kTrialDurationDays,
    this.trialStatus = 'active',
  });

  final String name;
  final String phone;
  final DateTime agreedAt;
  final DateTime startDate;
  final DateTime endDate;
  final DateTime serverNow;
  final String? pinHash;
  final String? lastDeviceId;
  final String? lastDeviceName;
  final String? lastPlatform;
  final int daysUsed;
  final int daysRemaining;
  final String trialStatus;

  Map<String, Object?> toJson() => {
        'name': name,
        'phone': phone,
        'agreed_at': agreedAt.toUtc().toIso8601String(),
        'start_date': startDate.toUtc().toIso8601String(),
        'end_date': endDate.toUtc().toIso8601String(),
        'server_now': serverNow.toUtc().toIso8601String(),
        'days_used': daysUsed,
        'days_remaining': daysRemaining,
        'trial_status': trialStatus,
      };
}

/// Pluggable interface for syncing registration and free-trial data to a cloud database.
abstract class SyncRemoteBackend {
  /// Upserts a user's registration and trial progress by unique [phone] number.
  /// If [phone] already exists on the server, keeps the original `startDate`
  /// and returns the server's current date (`serverNow`) for clock-tampering checks.
  Future<ServerRegistrationRecord> upsertByPhone({
    required String name,
    required String phone,
    required DateTime agreedAt,
    required DateTime startDate,
    required DateTime endDate,
    String? pinHash,
    DeviceSessionInfo? deviceInfo,
  });

  /// Authenticates an existing user by [phone] and [pin] against the remote backend.
  /// Returns `null` if no account exists for [phone].
  /// Throws [AuthInvalidCredentialsException] if the PIN does not match,
  /// or [AuthPinNotSetException] if the account has no PIN set yet.
  Future<ServerRegistrationRecord?> authenticateByPhone({
    required String phone,
    required String pin,
    DeviceSessionInfo? deviceInfo,
  });
}

/// Production backend: the Cloudflare Worker's `/api/legacy/trial/*` routes.
///
/// Older builds queried the database directly with a connection string that
/// was compiled into the app. Now only the Worker talks to the database, the
/// PIN is checked on the server, and PIN hashes never come back to the app.
class WorkerSyncBackend implements SyncRemoteBackend {
  WorkerSyncBackend({String? baseUrl, Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: baseUrl ?? aacWorkerBase(),
                connectTimeout: const Duration(seconds: 6),
                receiveTimeout: const Duration(seconds: 10),
              ),
            );

  final Dio _dio;

  static String _formatDateOnly(DateTime dt) {
    final d = TrialService.dateOnly(dt);
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  static Map<String, dynamic>? _deviceJson(DeviceSessionInfo? info) {
    if (info == null) return null;
    return {
      'deviceId': info.deviceId,
      'deviceName': info.deviceName,
      'platform': info.platform,
    };
  }

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body) async {
    final response = await _dio.post<dynamic>(
      path,
      data: jsonEncode(body),
      options: Options(
        responseType: ResponseType.plain,
        contentType: Headers.jsonContentType,
      ),
    );
    final data = response.data;
    if (data is Map<String, dynamic>) return data;
    return jsonDecode(data.toString()) as Map<String, dynamic>;
  }

  @override
  Future<ServerRegistrationRecord> upsertByPhone({
    required String name,
    required String phone,
    required DateTime agreedAt,
    required DateTime startDate,
    required DateTime endDate,
    String? pinHash,
    DeviceSessionInfo? deviceInfo,
  }) async {
    final normalizedPhone = phone.trim();
    final trimmedName = name.trim();
    final result = await _post('/api/legacy/trial/sync', {
      'phone': normalizedPhone,
      'name': trimmedName,
      'agreedAt': agreedAt.toUtc().toIso8601String(),
      'startDate': _formatDateOnly(startDate),
      'pinHash': pinHash,
      'device': _deviceJson(deviceInfo),
    });
    final row = result['record'];
    if (row is! Map) {
      throw StateError('Trial sync returned no record.');
    }
    return _rowToRecord(
      Map<String, dynamic>.from(row),
      fallbackName: trimmedName,
      fallbackPhone: normalizedPhone,
      fallbackAgreedAt: agreedAt,
    );
  }

  @override
  Future<ServerRegistrationRecord?> authenticateByPhone({
    required String phone,
    required String pin,
    DeviceSessionInfo? deviceInfo,
  }) async {
    final normalizedPhone = phone.trim();
    Map<String, dynamic> result;
    try {
      result = await _post('/api/legacy/trial/auth', {
        'phone': normalizedPhone,
        'pin': pin,
        'device': _deviceJson(deviceInfo),
      });
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status == 401) throw const AuthInvalidCredentialsException();
      if (status == 409) throw const AuthPinNotSetException();
      if (status == 429) {
        throw const AuthInvalidCredentialsException(
          'Too many wrong attempts. Try again in a few minutes.',
        );
      }
      rethrow;
    }
    if (result['found'] != true) return null;
    final row = result['record'];
    if (row is! Map) return null;
    return _rowToRecord(
      Map<String, dynamic>.from(row),
      fallbackName: '',
      fallbackPhone: normalizedPhone,
      fallbackAgreedAt: DateTime.now().toUtc(),
    );
  }

  ServerRegistrationRecord _rowToRecord(
    Map<String, dynamic> row, {
    required String fallbackName,
    required String fallbackPhone,
    required DateTime fallbackAgreedAt,
  }) {
    final serverStart =
        TrialService.dateOnly(DateTime.parse(row['start_date'].toString()));
    final serverEnd =
        TrialService.dateOnly(DateTime.parse(row['end_date'].toString()));
    final serverNow =
        TrialService.dateOnly(DateTime.parse(row['server_now'].toString()));
    final parsedAgreedAt =
        DateTime.tryParse(row['agreed_at']?.toString() ?? '')?.toUtc() ??
            fallbackAgreedAt.toUtc();
    final daysUsed = int.tryParse(row['days_used']?.toString() ?? '') ?? 0;
    final daysRemaining =
        int.tryParse(row['days_remaining']?.toString() ?? '') ??
            kTrialDurationDays;
    final trialStatus = (row['trial_status'] ?? 'active').toString();
    final pinHash = row['pin_hash']?.toString().trim();
    final lastDeviceId = row['last_device_id']?.toString().trim();
    final lastDeviceName = row['last_device_name']?.toString().trim();
    final lastPlatform = row['last_platform']?.toString().trim();

    return ServerRegistrationRecord(
      name: (row['name'] ?? fallbackName).toString(),
      phone: (row['phone'] ?? fallbackPhone).toString(),
      agreedAt: parsedAgreedAt,
      startDate: serverStart,
      endDate: serverEnd,
      serverNow: serverNow,
      pinHash: (pinHash != null && pinHash.isNotEmpty) ? pinHash : null,
      lastDeviceId:
          (lastDeviceId != null && lastDeviceId.isNotEmpty) ? lastDeviceId : null,
      lastDeviceName: (lastDeviceName != null && lastDeviceName.isNotEmpty)
          ? lastDeviceName
          : null,
      lastPlatform:
          (lastPlatform != null && lastPlatform.isNotEmpty) ? lastPlatform : null,
      daysUsed: daysUsed,
      daysRemaining: daysRemaining,
      trialStatus: trialStatus,
    );
  }
}

/// Safe offline-first / in-memory backend used in unit and widget tests.
class InMemorySyncBackend implements SyncRemoteBackend {
  InMemorySyncBackend({
    this.isAvailable = false,
    DateTime Function()? serverClock,
  }) : _serverClock = serverClock ?? DateTime.now;

  /// Whether internet / remote server is currently reachable.
  bool isAvailable;
  final DateTime Function() _serverClock;

  /// Unique index by phone number (`phone -> ServerRegistrationRecord`).
  final Map<String, ServerRegistrationRecord> _recordsByPhone = {};

  /// Exposed for testing to verify no duplicate records are created.
  Map<String, ServerRegistrationRecord> get recordsByPhone =>
      Map.unmodifiable(_recordsByPhone);

  @override
  Future<ServerRegistrationRecord> upsertByPhone({
    required String name,
    required String phone,
    required DateTime agreedAt,
    required DateTime startDate,
    required DateTime endDate,
    String? pinHash,
    DeviceSessionInfo? deviceInfo,
  }) async {
    if (!isAvailable) {
      throw StateError('No internet connection available.');
    }

    final normalizedPhone = phone.trim();
    final serverNow = TrialService.dateOnly(_serverClock());
    final existing = _recordsByPhone[normalizedPhone];

    if (existing != null) {
      final daysUsed = serverNow.difference(existing.startDate).inDays.clamp(
            0,
            kTrialDurationDays * 10,
          );
      final daysRemaining = existing.endDate
          .difference(serverNow)
          .inDays
          .clamp(0, kTrialDurationDays);
      final updated = ServerRegistrationRecord(
        name: name.trim(),
        phone: normalizedPhone,
        agreedAt: existing.agreedAt,
        startDate: existing.startDate,
        endDate: existing.endDate,
        serverNow: serverNow,
        pinHash: pinHash ?? existing.pinHash,
        lastDeviceId: deviceInfo?.deviceId ?? existing.lastDeviceId,
        lastDeviceName: deviceInfo?.deviceName ?? existing.lastDeviceName,
        lastPlatform: deviceInfo?.platform ?? existing.lastPlatform,
        daysUsed: daysUsed,
        daysRemaining: daysRemaining,
        trialStatus: daysRemaining > 0 ? 'active' : 'expired',
      );
      _recordsByPhone[normalizedPhone] = updated;
      return updated;
    }

    final authoritativeStart =
        startDate.isAfter(serverNow) ? serverNow : startDate;
    final authoritativeEnd =
        authoritativeStart.add(const Duration(days: kTrialDurationDays));
    final daysUsed = serverNow.difference(authoritativeStart).inDays.clamp(
          0,
          kTrialDurationDays * 10,
        );
    final daysRemaining = authoritativeEnd
        .difference(serverNow)
        .inDays
        .clamp(0, kTrialDurationDays);

    final created = ServerRegistrationRecord(
      name: name.trim(),
      phone: normalizedPhone,
      agreedAt: agreedAt,
      startDate: authoritativeStart,
      endDate: authoritativeEnd,
      serverNow: serverNow,
      pinHash: pinHash,
      lastDeviceId: deviceInfo?.deviceId,
      lastDeviceName: deviceInfo?.deviceName,
      lastPlatform: deviceInfo?.platform,
      daysUsed: daysUsed,
      daysRemaining: daysRemaining,
      trialStatus: daysRemaining > 0 ? 'active' : 'expired',
    );
    _recordsByPhone[normalizedPhone] = created;
    return created;
  }

  @override
  Future<ServerRegistrationRecord?> authenticateByPhone({
    required String phone,
    required String pin,
    DeviceSessionInfo? deviceInfo,
  }) async {
    if (!isAvailable) {
      throw StateError('No internet connection available.');
    }
    final normalizedPhone = phone.trim();
    final existing = _recordsByPhone[normalizedPhone];
    if (existing == null) return null;
    final storedHash = existing.pinHash;
    if (storedHash == null || storedHash.isEmpty) {
      throw const AuthPinNotSetException();
    }
    if (!AuthSecurity.verifySecret(pin, storedHash)) {
      throw const AuthInvalidCredentialsException();
    }
    return upsertByPhone(
      name: existing.name,
      phone: existing.phone,
      agreedAt: existing.agreedAt,
      startDate: existing.startDate,
      endDate: existing.endDate,
      pinHash: storedHash,
      deviceInfo: deviceInfo,
    );
  }
}

/// Synchronizes local registration and free-trial usage records with the
/// Neon PostgreSQL database when internet connectivity is available.
class SyncService {
  SyncService({
    required TrialService trialService,
    SyncRemoteBackend? backend,
    DeviceInfoService? deviceInfoService,
    Stream<bool>? connectivityStream,
    this.onSynced,
  })  : _trialService = trialService,
        _backend = backend ?? _createDefaultBackend(),
        _deviceInfoService = deviceInfoService {
    if (connectivityStream != null) {
      _connectivitySub = connectivityStream.listen((isOnline) {
        if (isOnline) {
          syncIfNeeded();
        }
      });
    } else if (!_isFlutterTestEnv) {
      try {
        _deviceConnectivitySub =
            Connectivity().onConnectivityChanged.listen((results) {
          final isOnline =
              results.any((r) => r != ConnectivityResult.none);
          if (isOnline) {
            syncIfNeeded();
          }
        });
      } catch (_) {}
    }
  }

  static bool get _isFlutterTestEnv =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  static SyncRemoteBackend _createDefaultBackend() {
    if (_isFlutterTestEnv) {
      return InMemorySyncBackend(isAvailable: false);
    }
    return WorkerSyncBackend();
  }

  final TrialService _trialService;
  final SyncRemoteBackend _backend;
  final DeviceInfoService? _deviceInfoService;
  final void Function(TrialState updatedState)? onSynced;

  StreamSubscription<bool>? _connectivitySub;
  StreamSubscription<List<ConnectivityResult>>? _deviceConnectivitySub;
  bool _isSyncing = false;

  /// Safely attempts to sync the user's registration and trial day count to Neon.
  /// When [force] is true, syncs even if `synced == true` so the server's
  /// `last_opened_date`, `days_used`, and `days_remaining` are refreshed.
  Future<bool> syncIfNeeded({bool force = false}) async {
    if (_isSyncing) return false;
    _isSyncing = true;

    try {
      final state = await _trialService.loadAndCheckTrial();
      if (!state.isRegistered) {
        return false;
      }
      if (state.synced && !force) {
        return false;
      }

      final pinHash = await _trialService.getStoredPinHash();
      final deviceInfo = await _deviceInfoService?.getDeviceInfo();
      final record = await _backend.upsertByPhone(
        name: state.name,
        phone: state.phone,
        agreedAt: state.agreedAt ?? DateTime.now().toUtc(),
        startDate:
            state.startDate ?? TrialService.dateOnly(DateTime.now()),
        endDate: state.endDate ??
            TrialService.dateOnly(DateTime.now())
                .add(const Duration(days: kTrialDurationDays)),
        pinHash: pinHash,
        deviceInfo: deviceInfo,
      );

      final updatedState = await _trialService.markSynced(
        serverStartDate: record.startDate,
        serverCurrentDate: record.serverNow,
      );
      onSynced?.call(updatedState);
      return true;
    } catch (_) {
      // Offline or temporary network failure: keep local state and retry later.
      return false;
    } finally {
      _isSyncing = false;
    }
  }

  /// Signs in with [phone] and [pin].
  /// Works 100% offline: checks locally cached credentials first, tries remote
  /// sync when available, and falls back seamlessly to local offline sign-in
  /// when there is no internet or the server is unreachable.
  Future<AuthSignInResult> signIn({
    required String phone,
    required String pin,
  }) async {
    final offlineState = await _trialService.signInOffline(
      phone: phone,
      pin: pin,
    );
    if (offlineState != null) {
      onSynced?.call(offlineState);
      // Best-effort background refresh when online.
      unawaited(syncIfNeeded(force: true));
      return AuthSignInResult.success(offlineState, isOffline: true);
    }

    final hasLocalForPhone =
        await _trialService.hasLocalAccountForPhone(phone);

    if (!_isFlutterTestEnv && _backend is WorkerSyncBackend) {
      try {
        final results = await Connectivity().checkConnectivity();
        if (results.every((r) => r == ConnectivityResult.none)) {
          return await _offlineFallbackSignIn(
            phone: phone,
            pin: pin,
            hasLocalForPhone: hasLocalForPhone,
          );
        }
      } catch (_) {}
    }

    try {
      final deviceInfo = await _deviceInfoService?.getDeviceInfo();
      final record = await _backend.authenticateByPhone(
        phone: phone,
        pin: pin,
        deviceInfo: deviceInfo,
      );
      if (record == null) {
        return AuthSignInResult.notFound();
      }
      final restored = await _trialService.restoreSessionFromServer(
        name: record.name,
        phone: record.phone,
        pinHash: record.pinHash ?? AuthSecurity.hashSecret(pin),
        agreedAt: record.agreedAt,
        startDate: record.startDate,
        serverCurrentDate: record.serverNow,
      );
      onSynced?.call(restored);
      return AuthSignInResult.success(restored, isOffline: false);
    } on AuthInvalidCredentialsException {
      return AuthSignInResult.invalidCredentials();
    } on AuthPinNotSetException {
      return AuthSignInResult.pinNotSet();
    } on DioException catch (e) {
      debugPrint(
          'Sign-In DioException (falling back to offline): ${e.type} ${e.message} ${e.response?.statusCode}');
      return _offlineFallbackSignIn(
        phone: phone,
        pin: pin,
        hasLocalForPhone: hasLocalForPhone,
      );
    } catch (e) {
      debugPrint('Sign-In offline fallback: $e');
      return _offlineFallbackSignIn(
        phone: phone,
        pin: pin,
        hasLocalForPhone: hasLocalForPhone,
      );
    }
  }

  Future<AuthSignInResult> _offlineFallbackSignIn({
    required String phone,
    required String pin,
    required bool hasLocalForPhone,
  }) async {
    if (hasLocalForPhone) {
      // Account exists locally on this device and the PIN did not match.
      return AuthSignInResult.invalidCredentials();
    }
    // No local account for this phone and the server could not confirm one.
    // Do not create an account from a sign-in attempt: send the user to Sign Up.
    return AuthSignInResult.notFound();
  }

  void dispose() {
    _connectivitySub?.cancel();
    _deviceConnectivitySub?.cancel();
  }

  /// Exports custom words along with their local image and recording blobs for sync.
  Future<Map<String, dynamic>> buildCustomVocabularySyncPayload(
    Repository repository,
  ) =>
      repository.exportBackup();

  /// Restores synced custom words and their media files into local app storage.
  Future<void> applyCustomVocabularySyncPayload(
    Repository repository,
    Map<String, dynamic> payload, {
    Directory? mediaDirOverride,
  }) =>
      repository.importBackup(payload, mediaDirOverride: mediaDirOverride);
}
