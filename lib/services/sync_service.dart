import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../app_config.dart';
import 'trial_service.dart';

/// Represents the registration and trial record stored in the remote Neon database.
class ServerRegistrationRecord {
  const ServerRegistrationRecord({
    required this.name,
    required this.phone,
    required this.agreedAt,
    required this.startDate,
    required this.endDate,
    required this.serverNow,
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
  });
}

/// Production backend that connects directly to Neon Serverless PostgreSQL
/// (`kNeonDatabaseUrl`) over HTTPS (`https://<neon-host>/sql`).
///
/// Automatically creates the `aac_trial_users` table if needed and performs
/// an atomic `INSERT ... ON CONFLICT (phone) DO UPDATE` to record:
/// - `phone` (UNIQUE), `name`, `agreed_at`
/// - `start_date`, `end_date`, `last_opened_date`
/// - `days_used`, `days_remaining`, `trial_status` ('active' / 'expired')
class NeonPostgresSyncBackend implements SyncRemoteBackend {
  NeonPostgresSyncBackend({
    String connectionString = kNeonDatabaseUrl,
    Dio? dio,
  })  : _connectionString = connectionString.trim(),
        _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 10),
                receiveTimeout: const Duration(seconds: 10),
              ),
            );

  final String _connectionString;
  final Dio _dio;
  bool _tableInitialized = false;

  /// Normalizes the connection string for Neon's HTTPS SQL driver header.
  String get normalizedHeaderConnectionString {
    final uri = Uri.parse(_connectionString);
    final cleanQuery = Map<String, String>.from(uri.queryParameters)
      ..remove('channel_binding');
    return uri
        .replace(
          queryParameters: cleanQuery.isEmpty ? null : cleanQuery,
        )
        .toString();
  }

  /// Derives the HTTPS SQL endpoint (`https://<host>/sql`) from the Neon URL.
  String get sqlEndpointUrl {
    final uri = Uri.parse(_connectionString);
    return 'https://${uri.host}/sql';
  }

  static const String createTableSql = '''
CREATE TABLE IF NOT EXISTS aac_trial_users (
  id SERIAL PRIMARY KEY,
  phone VARCHAR(20) NOT NULL UNIQUE,
  name TEXT NOT NULL,
  agreed_at TIMESTAMPTZ NOT NULL,
  start_date DATE NOT NULL,
  end_date DATE NOT NULL,
  last_opened_date DATE NOT NULL DEFAULT CURRENT_DATE,
  days_used INTEGER NOT NULL DEFAULT 0,
  days_remaining INTEGER NOT NULL DEFAULT 60,
  trial_status VARCHAR(20) NOT NULL DEFAULT 'active',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
''';

  static const String upsertTrialUserSql = r'''
INSERT INTO aac_trial_users (
  phone, name, agreed_at, start_date, end_date, last_opened_date, days_used, days_remaining, trial_status, updated_at
) VALUES (
  $1,
  $2,
  $3::timestamptz,
  LEAST($4::date, CURRENT_DATE),
  (LEAST($4::date, CURRENT_DATE) + ($5::int * INTERVAL '1 day'))::date,
  CURRENT_DATE,
  GREATEST(0, CURRENT_DATE - LEAST($4::date, CURRENT_DATE)),
  GREATEST(0, (LEAST($4::date, CURRENT_DATE) + ($5::int * INTERVAL '1 day'))::date - CURRENT_DATE),
  CASE WHEN CURRENT_DATE < (LEAST($4::date, CURRENT_DATE) + ($5::int * INTERVAL '1 day'))::date THEN 'active' ELSE 'expired' END,
  NOW()
)
ON CONFLICT (phone) DO UPDATE SET
  name = EXCLUDED.name,
  end_date = (aac_trial_users.start_date + ($5::int * INTERVAL '1 day'))::date,
  last_opened_date = GREATEST(aac_trial_users.last_opened_date, CURRENT_DATE),
  days_used = GREATEST(0, CURRENT_DATE - aac_trial_users.start_date),
  days_remaining = GREATEST(0, (aac_trial_users.start_date + ($5::int * INTERVAL '1 day'))::date - CURRENT_DATE),
  trial_status = CASE WHEN CURRENT_DATE < (aac_trial_users.start_date + ($5::int * INTERVAL '1 day'))::date THEN 'active' ELSE 'expired' END,
  updated_at = NOW()
RETURNING
  phone,
  name,
  agreed_at::text AS agreed_at,
  start_date::text AS start_date,
  end_date::text AS end_date,
  CURRENT_DATE::text AS server_now,
  days_used,
  days_remaining,
  trial_status;
''';

  Future<Map<String, dynamic>> _executeSql(
    String query, [
    List<Object?> params = const [],
  ]) async {
    final response = await _dio.post<dynamic>(
      sqlEndpointUrl,
      data: jsonEncode({
        'query': query,
        'params': params,
      }),
      options: Options(
        responseType: ResponseType.plain,
        headers: {
          'Neon-Connection-String': normalizedHeaderConnectionString,
          'Content-Type': 'application/json',
        },
      ),
    );

    if (response.statusCode != 200 || response.data == null) {
      throw StateError('Neon SQL request failed with ${response.statusCode}');
    }

    if (response.data is Map<String, dynamic>) {
      return response.data as Map<String, dynamic>;
    }
    return jsonDecode(response.data.toString()) as Map<String, dynamic>;
  }

  Future<void> ensureTableExists() async {
    if (_tableInitialized) return;
    await _executeSql(createTableSql);
    _tableInitialized = true;
  }

  static String _formatDateOnly(DateTime dt) {
    final d = TrialService.dateOnly(dt);
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  @override
  Future<ServerRegistrationRecord> upsertByPhone({
    required String name,
    required String phone,
    required DateTime agreedAt,
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    await ensureTableExists();

    final normalizedPhone = phone.trim();
    final trimmedName = name.trim();
    final startDateStr = _formatDateOnly(startDate);

    final result = await _executeSql(
      upsertTrialUserSql,
      [
        normalizedPhone,
        trimmedName,
        agreedAt.toUtc().toIso8601String(),
        startDateStr,
        kTrialDurationDays,
      ],
    );

    final rows = result['rows'] as List<dynamic>?;
    if (rows == null || rows.isEmpty) {
      throw StateError('Neon upsert returned no rows.');
    }

    final row = Map<String, dynamic>.from(rows.first as Map);
    final serverStart =
        TrialService.dateOnly(DateTime.parse(row['start_date'].toString()));
    final serverEnd =
        TrialService.dateOnly(DateTime.parse(row['end_date'].toString()));
    final serverNow =
        TrialService.dateOnly(DateTime.parse(row['server_now'].toString()));
    final parsedAgreedAt =
        DateTime.tryParse(row['agreed_at']?.toString() ?? '')?.toUtc() ??
            agreedAt.toUtc();
    final daysUsed = int.tryParse(row['days_used']?.toString() ?? '') ?? 0;
    final daysRemaining =
        int.tryParse(row['days_remaining']?.toString() ?? '') ??
            kTrialDurationDays;
    final trialStatus = (row['trial_status'] ?? 'active').toString();

    return ServerRegistrationRecord(
      name: (row['name'] ?? trimmedName).toString(),
      phone: (row['phone'] ?? normalizedPhone).toString(),
      agreedAt: parsedAgreedAt,
      startDate: serverStart,
      endDate: serverEnd,
      serverNow: serverNow,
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
      daysUsed: daysUsed,
      daysRemaining: daysRemaining,
      trialStatus: daysRemaining > 0 ? 'active' : 'expired',
    );
    _recordsByPhone[normalizedPhone] = created;
    return created;
  }
}

/// Synchronizes local registration and free-trial usage records with the
/// Neon PostgreSQL database when internet connectivity is available.
class SyncService {
  SyncService({
    required TrialService trialService,
    SyncRemoteBackend? backend,
    Stream<bool>? connectivityStream,
    this.onSynced,
  })  : _trialService = trialService,
        _backend = backend ?? _createDefaultBackend() {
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
    return NeonPostgresSyncBackend();
  }

  final TrialService _trialService;
  final SyncRemoteBackend _backend;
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

      final record = await _backend.upsertByPhone(
        name: state.name,
        phone: state.phone,
        agreedAt: state.agreedAt ?? DateTime.now().toUtc(),
        startDate:
            state.startDate ?? TrialService.dateOnly(DateTime.now()),
        endDate: state.endDate ??
            TrialService.dateOnly(DateTime.now())
                .add(const Duration(days: kTrialDurationDays)),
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

  void dispose() {
    _connectivitySub?.cancel();
    _deviceConnectivitySub?.cancel();
  }
}
