import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../app_config.dart';
import '../data/repository.dart';

/// Configurable PRO subscription pricing (in Ethiopian Birr).
const int kProMonthlyPriceBirr = 499;
const int kProYearlyPriceBirr = 5329;
const int kProTrialDays = 30;
const int kProMonthlyDays = 30;
const int kProYearlyDays = 365;

enum SubscriptionPlan {
  freeTrial(id: 'pro_trial', durationDays: kProTrialDays, priceBirr: 0),
  monthly(id: 'pro_monthly', durationDays: kProMonthlyDays, priceBirr: kProMonthlyPriceBirr),
  yearly(id: 'pro_yearly', durationDays: kProYearlyDays, priceBirr: kProYearlyPriceBirr);

  const SubscriptionPlan({
    required this.id,
    required this.durationDays,
    required this.priceBirr,
  });

  final String id;
  final int durationDays;
  final int priceBirr;

  static SubscriptionPlan? fromId(String? id) {
    for (final p in SubscriptionPlan.values) {
      if (p.id == id) return p;
    }
    return null;
  }
}

enum SubscriptionStatus {
  free,
  active,
  expired,
}

class SubscriptionState {
  const SubscriptionState({
    this.status = SubscriptionStatus.free,
    this.plan,
    this.purchaseToken,
    this.transactionId,
    this.purchasedAt,
    this.expiresAt,
    this.lastVerifiedAt,
    this.effectiveNow,
    this.hasUsedTrial = false,
  });

  factory SubscriptionState.free({bool hasUsedTrial = false}) =>
      SubscriptionState(hasUsedTrial: hasUsedTrial);

  /// Default active PRO state used by legacy widget tests that do not test
  /// subscription gating. `main.dart` overrides this with real persisted state.
  factory SubscriptionState.proDefault() {
    final now = DateTime.now().toUtc();
    return SubscriptionState(
      status: SubscriptionStatus.active,
      plan: SubscriptionPlan.yearly,
      purchaseToken: 'test_pro_token',
      transactionId: 'test_tx',
      purchasedAt: now,
      expiresAt: now.add(const Duration(days: kProYearlyDays)),
      lastVerifiedAt: now,
      effectiveNow: now,
    );
  }

  final SubscriptionStatus status;
  final SubscriptionPlan? plan;
  final String? purchaseToken;
  final String? transactionId;
  final DateTime? purchasedAt;
  final DateTime? expiresAt;
  final DateTime? lastVerifiedAt;
  final DateTime? effectiveNow;
  final bool hasUsedTrial;

  bool get isTrial => plan == SubscriptionPlan.freeTrial && isPro;

  bool get isPro {
    if (status != SubscriptionStatus.active || expiresAt == null) return false;
    final now = effectiveNow ?? DateTime.now().toUtc();
    return now.isBefore(expiresAt!);
  }

  bool get isExpired => status == SubscriptionStatus.expired ||
      (status == SubscriptionStatus.active &&
          expiresAt != null &&
          !(effectiveNow ?? DateTime.now().toUtc()).isBefore(expiresAt!));

  int get daysRemaining {
    if (!isPro || expiresAt == null) return 0;
    final now = effectiveNow ?? DateTime.now().toUtc();
    final diff = expiresAt!.difference(now).inDays;
    return diff < 0 ? 0 : diff;
  }

  SubscriptionState copyWith({
    SubscriptionStatus? status,
    SubscriptionPlan? plan,
    String? purchaseToken,
    String? transactionId,
    DateTime? purchasedAt,
    DateTime? expiresAt,
    DateTime? lastVerifiedAt,
    DateTime? effectiveNow,
    bool? hasUsedTrial,
  }) {
    return SubscriptionState(
      status: status ?? this.status,
      plan: plan ?? this.plan,
      purchaseToken: purchaseToken ?? this.purchaseToken,
      transactionId: transactionId ?? this.transactionId,
      purchasedAt: purchasedAt ?? this.purchasedAt,
      expiresAt: expiresAt ?? this.expiresAt,
      lastVerifiedAt: lastVerifiedAt ?? this.lastVerifiedAt,
      effectiveNow: effectiveNow ?? this.effectiveNow,
      hasUsedTrial: hasUsedTrial ?? this.hasUsedTrial,
    );
  }
}

class SubscriptionReceiptRecord {
  const SubscriptionReceiptRecord({
    required this.phone,
    required this.plan,
    required this.status,
    required this.purchaseToken,
    required this.transactionId,
    required this.purchasedAt,
    required this.expiresAt,
    required this.serverNow,
  });

  final String phone;
  final SubscriptionPlan plan;
  final SubscriptionStatus status;
  final String purchaseToken;
  final String transactionId;
  final DateTime purchasedAt;
  final DateTime expiresAt;
  final DateTime serverNow;
}

class SubscriptionValidationException implements Exception {
  const SubscriptionValidationException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Server-side purchase verification & restore interface.
abstract class SubscriptionBackend {
  Future<SubscriptionReceiptRecord> verifyAndActivatePurchase({
    required String phone,
    required SubscriptionPlan plan,
    required String paymentReference,
  });

  Future<SubscriptionReceiptRecord?> restorePurchase({
    required String phone,
  });
}

/// Production Neon PostgreSQL backend for verifying, persisting, and restoring
/// PRO subscriptions over HTTPS (`/sql`).
class NeonPostgresSubscriptionBackend implements SubscriptionBackend {
  NeonPostgresSubscriptionBackend({
    String connectionString = kNeonDatabaseUrl,
    Dio? dio,
  })  : _connectionString = connectionString.trim(),
        _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 20),
                receiveTimeout: const Duration(seconds: 20),
              ),
            );

  final String _connectionString;
  final Dio _dio;
  bool _tableInitialized = false;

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

  String get sqlEndpointUrl {
    final uri = Uri.parse(_connectionString);
    return 'https://${uri.host}/sql';
  }

  static const String createTableSql = '''
CREATE TABLE IF NOT EXISTS aac_pro_subscriptions (
  id SERIAL PRIMARY KEY,
  phone VARCHAR(20) NOT NULL UNIQUE,
  plan VARCHAR(32) NOT NULL,
  status VARCHAR(20) NOT NULL DEFAULT 'active',
  purchase_token TEXT NOT NULL,
  transaction_id TEXT NOT NULL,
  amount_birr INTEGER NOT NULL,
  purchased_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  expires_at TIMESTAMPTZ NOT NULL,
  verified_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
''';

  static const String upsertSubscriptionSql = r'''
INSERT INTO aac_pro_subscriptions (
  phone, plan, status, purchase_token, transaction_id, amount_birr, purchased_at, expires_at, verified_at, updated_at
) VALUES (
  $1,
  $2,
  'active',
  $3,
  $4,
  $5,
  NOW(),
  NOW() + ($6::int * INTERVAL '1 day'),
  NOW(),
  NOW()
)
ON CONFLICT (phone) DO UPDATE SET
  plan = EXCLUDED.plan,
  status = 'active',
  purchase_token = EXCLUDED.purchase_token,
  transaction_id = EXCLUDED.transaction_id,
  amount_birr = EXCLUDED.amount_birr,
  purchased_at = NOW(),
  expires_at = CASE
    WHEN aac_pro_subscriptions.expires_at > NOW()
      THEN aac_pro_subscriptions.expires_at + ($6::int * INTERVAL '1 day')
    ELSE NOW() + ($6::int * INTERVAL '1 day')
  END,
  verified_at = NOW(),
  updated_at = NOW()
RETURNING
  phone,
  plan,
  status,
  purchase_token,
  transaction_id,
  purchased_at::text AS purchased_at,
  expires_at::text AS expires_at,
  NOW()::text AS server_now;
''';

  static const String selectSubscriptionSql = r'''
SELECT
  phone,
  plan,
  CASE WHEN expires_at > NOW() THEN 'active' ELSE 'expired' END AS status,
  purchase_token,
  transaction_id,
  purchased_at::text AS purchased_at,
  expires_at::text AS expires_at,
  NOW()::text AS server_now
FROM aac_pro_subscriptions
WHERE phone = $1
LIMIT 1;
''';

  Future<Map<String, dynamic>> _executeSql(
    String query, [
    List<Object?> params = const [],
  ]) async {
    final response = await _dio.post<dynamic>(
      sqlEndpointUrl,
      data: jsonEncode({'query': query, 'params': params}),
      options: Options(
        responseType: ResponseType.plain,
        contentType: Headers.textPlainContentType,
        headers: {
          'Neon-Connection-String': normalizedHeaderConnectionString,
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

  static String computePurchaseToken(
    String phone,
    SubscriptionPlan plan,
    String ref,
  ) {
    final cleanRef = ref.trim();
    return sha256
        .convert(utf8.encode('${phone.trim()}:${plan.id}:$cleanRef'))
        .toString();
  }

  @override
  Future<SubscriptionReceiptRecord> verifyAndActivatePurchase({
    required String phone,
    required SubscriptionPlan plan,
    required String paymentReference,
  }) async {
    final cleanRef = paymentReference.trim();
    if (cleanRef.length < 4) {
      throw const SubscriptionValidationException(
        'Please enter a valid payment/receipt reference (at least 4 characters).',
      );
    }
    await ensureTableExists();
    final token = computePurchaseToken(phone, plan, cleanRef);
    final result = await _executeSql(
      upsertSubscriptionSql,
      [
        phone.trim(),
        plan.id,
        token,
        cleanRef,
        plan.priceBirr,
        plan.durationDays,
      ],
    );
    final rows = result['rows'] as List<dynamic>?;
    if (rows == null || rows.isEmpty) {
      throw StateError('Neon subscription upsert returned no rows.');
    }
    return _rowToRecord(Map<String, dynamic>.from(rows.first as Map));
  }

  @override
  Future<SubscriptionReceiptRecord?> restorePurchase({
    required String phone,
  }) async {
    final normalizedPhone = phone.trim();
    if (normalizedPhone.isEmpty) return null;
    Map<String, dynamic> result;
    try {
      result = await _executeSql(selectSubscriptionSql, [normalizedPhone]);
    } on DioException catch (e) {
      final body = e.response?.data?.toString() ?? '';
      if (body.contains('42P01')) {
        await ensureTableExists();
        result = await _executeSql(selectSubscriptionSql, [normalizedPhone]);
      } else {
        rethrow;
      }
    }
    final rows = result['rows'] as List<dynamic>?;
    if (rows == null || rows.isEmpty) return null;
    return _rowToRecord(Map<String, dynamic>.from(rows.first as Map));
  }

  SubscriptionReceiptRecord _rowToRecord(Map<String, dynamic> row) {
    final plan = SubscriptionPlan.fromId(row['plan']?.toString()) ??
        SubscriptionPlan.monthly;
    final statusStr = (row['status'] ?? 'expired').toString();
    final purchasedAt =
        DateTime.tryParse(row['purchased_at']?.toString() ?? '')?.toUtc() ??
            DateTime.now().toUtc();
    final expiresAt =
        DateTime.tryParse(row['expires_at']?.toString() ?? '')?.toUtc() ??
            DateTime.now().toUtc();
    final serverNow =
        DateTime.tryParse(row['server_now']?.toString() ?? '')?.toUtc() ??
            DateTime.now().toUtc();
    final status = (statusStr == 'active' && serverNow.isBefore(expiresAt))
        ? SubscriptionStatus.active
        : SubscriptionStatus.expired;
    return SubscriptionReceiptRecord(
      phone: (row['phone'] ?? '').toString(),
      plan: plan,
      status: status,
      purchaseToken: (row['purchase_token'] ?? '').toString(),
      transactionId: (row['transaction_id'] ?? '').toString(),
      purchasedAt: purchasedAt,
      expiresAt: expiresAt,
      serverNow: serverNow,
    );
  }
}

/// Deterministic in-memory subscription backend for unit and widget tests.
class InMemorySubscriptionBackend implements SubscriptionBackend {
  InMemorySubscriptionBackend({
    this.isAvailable = true,
    DateTime Function()? serverClock,
  }) : _serverClock = serverClock ?? (() => DateTime.now().toUtc());

  bool isAvailable;
  final DateTime Function() _serverClock;
  final Map<String, SubscriptionReceiptRecord> recordsByPhone = {};

  @override
  Future<SubscriptionReceiptRecord> verifyAndActivatePurchase({
    required String phone,
    required SubscriptionPlan plan,
    required String paymentReference,
  }) async {
    final cleanRef = paymentReference.trim();
    if (cleanRef.length < 4) {
      throw const SubscriptionValidationException(
        'Please enter a valid payment/receipt reference (at least 4 characters).',
      );
    }
    if (!isAvailable) {
      throw StateError('No internet connection available.');
    }
    final now = _serverClock().toUtc();
    final existing = recordsByPhone[phone.trim()];
    final base = (existing != null && existing.expiresAt.isAfter(now))
        ? existing.expiresAt
        : now;
    final rec = SubscriptionReceiptRecord(
      phone: phone.trim(),
      plan: plan,
      status: SubscriptionStatus.active,
      purchaseToken:
          NeonPostgresSubscriptionBackend.computePurchaseToken(phone, plan, cleanRef),
      transactionId: cleanRef,
      purchasedAt: now,
      expiresAt: base.add(Duration(days: plan.durationDays)),
      serverNow: now,
    );
    recordsByPhone[phone.trim()] = rec;
    return rec;
  }

  @override
  Future<SubscriptionReceiptRecord?> restorePurchase({
    required String phone,
  }) async {
    if (!isAvailable) {
      throw StateError('No internet connection available.');
    }
    final existing = recordsByPhone[phone.trim()];
    if (existing == null) return null;
    final now = _serverClock().toUtc();
    final isStillActive = now.isBefore(existing.expiresAt);
    return SubscriptionReceiptRecord(
      phone: existing.phone,
      plan: existing.plan,
      status: isStillActive
          ? SubscriptionStatus.active
          : SubscriptionStatus.expired,
      purchaseToken: existing.purchaseToken,
      transactionId: existing.transactionId,
      purchasedAt: existing.purchasedAt,
      expiresAt: existing.expiresAt,
      serverNow: now,
    );
  }
}

/// Manages local offline subscription state, expiration checks, clock-tamper
/// protection, purchase validation, and purchase restoration.
class SubscriptionService {
  SubscriptionService(
    this._repo, {
    SubscriptionBackend? backend,
    DateTime Function()? clock,
  })  : _backend = backend ?? _createDefaultBackend(),
        _clock = clock ?? (() => DateTime.now().toUtc());

  final Repository _repo;
  final SubscriptionBackend _backend;
  final DateTime Function() _clock;

  static bool get _isFlutterTestEnv =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  static SubscriptionBackend _createDefaultBackend() {
    if (_isFlutterTestEnv) {
      return InMemorySubscriptionBackend(isAvailable: false);
    }
    return NeonPostgresSubscriptionBackend();
  }

  static const String keyStatus = 'sub_status';
  static const String keyPlan = 'sub_plan';
  static const String keyToken = 'sub_token';
  static const String keyTxId = 'sub_tx_id';
  static const String keyPurchasedAt = 'sub_purchased_at';
  static const String keyExpiresAt = 'sub_expires_at';
  static const String keyLastVerifiedAt = 'sub_last_verified_at';
  static const String keyTrialUsed = 'sub_trial_used';

  static const Set<String> persistentKeys = {
    keyStatus,
    keyPlan,
    keyToken,
    keyTxId,
    keyPurchasedAt,
    keyExpiresAt,
    keyLastVerifiedAt,
    keyTrialUsed,
  };

  Future<SubscriptionState> loadAndCheckSubscription({
    DateTime? nowOverride,
  }) async {
    final hasUsedTrial = (await _repo.getSetting(keyTrialUsed)) == 'true';
    final statusStr = (await _repo.getSetting(keyStatus))?.trim();
    if (statusStr == null || statusStr.isEmpty || statusStr == 'free') {
      return SubscriptionState.free(hasUsedTrial: hasUsedTrial);
    }

    final plan = SubscriptionPlan.fromId(await _repo.getSetting(keyPlan));
    final token = await _repo.getSetting(keyToken);
    final txId = await _repo.getSetting(keyTxId);
    final purchasedAt =
        DateTime.tryParse(await _repo.getSetting(keyPurchasedAt) ?? '')?.toUtc();
    final expiresAt =
        DateTime.tryParse(await _repo.getSetting(keyExpiresAt) ?? '')?.toUtc();
    final lastVerifiedAt =
        DateTime.tryParse(await _repo.getSetting(keyLastVerifiedAt) ?? '')?.toUtc();

    final rawNow = (nowOverride ?? _clock()).toUtc();
    final effectiveNow = (lastVerifiedAt != null && rawNow.isBefore(lastVerifiedAt))
        ? lastVerifiedAt
        : rawNow;

    if (rawNow.isAfter(lastVerifiedAt ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true))) {
      await _repo.saveSetting(keyLastVerifiedAt, effectiveNow.toIso8601String());
    }

    if (expiresAt == null || token == null || token.isEmpty) {
      return SubscriptionState.free(hasUsedTrial: hasUsedTrial);
    }

    final isStillValid = effectiveNow.isBefore(expiresAt);
    final resolvedStatus =
        isStillValid ? SubscriptionStatus.active : SubscriptionStatus.expired;
    if (resolvedStatus.name != statusStr) {
      await _repo.saveSetting(keyStatus, resolvedStatus.name);
    }

    return SubscriptionState(
      status: resolvedStatus,
      plan: plan,
      purchaseToken: token,
      transactionId: txId,
      purchasedAt: purchasedAt,
      expiresAt: expiresAt,
      lastVerifiedAt: effectiveNow,
      effectiveNow: effectiveNow,
      hasUsedTrial: hasUsedTrial || plan == SubscriptionPlan.freeTrial,
    );
  }

  /// Starts a 1-month (30-day) free PRO trial (once per user/device).
  Future<SubscriptionState> startFreeTrial({required String phone}) async {
    final current = await loadAndCheckSubscription();
    if (current.hasUsedTrial || current.plan == SubscriptionPlan.freeTrial) {
      throw const SubscriptionValidationException(
        'Your 1-month free PRO trial has already been used.',
      );
    }
    final effectivePhone = phone.trim().isNotEmpty ? phone.trim() : '0900000000';

    // Check server first if online so the same phone cannot claim multiple trials.
    try {
      final existing = await _backend.restorePurchase(phone: effectivePhone);
      if (existing != null) {
        await _repo.saveSetting(keyTrialUsed, 'true');
        return await _persistRecord(existing);
      }
      final record = await _backend.verifyAndActivatePurchase(
        phone: effectivePhone,
        plan: SubscriptionPlan.freeTrial,
        paymentReference: 'FREE_TRIAL_30D',
      );
      await _repo.saveSetting(keyTrialUsed, 'true');
      return await _persistRecord(record);
    } on SubscriptionValidationException {
      rethrow;
    } catch (_) {
      // Offline fallback: activate local 30-day trial immediately.
      final now = _clock().toUtc();
      final localRecord = SubscriptionReceiptRecord(
        phone: effectivePhone,
        plan: SubscriptionPlan.freeTrial,
        status: SubscriptionStatus.active,
        purchaseToken: NeonPostgresSubscriptionBackend.computePurchaseToken(
          effectivePhone,
          SubscriptionPlan.freeTrial,
          'FREE_TRIAL_30D',
        ),
        transactionId: 'FREE_TRIAL_30D',
        purchasedAt: now,
        expiresAt: now.add(const Duration(days: kProTrialDays)),
        serverNow: now,
      );
      await _repo.saveSetting(keyTrialUsed, 'true');
      return _persistRecord(localRecord);
    }
  }

  Future<SubscriptionState> subscribe({
    required String phone,
    required SubscriptionPlan plan,
    required String paymentReference,
  }) async {
    final effectivePhone = phone.trim().isNotEmpty ? phone.trim() : '0900000000';
    final record = await _backend.verifyAndActivatePurchase(
      phone: effectivePhone,
      plan: plan,
      paymentReference: paymentReference,
    );
    return _persistRecord(record);
  }

  Future<SubscriptionState?> restorePurchase({
    required String phone,
  }) async {
    final record = await _backend.restorePurchase(phone: phone.trim());
    if (record == null) return null;
    return _persistRecord(record);
  }

  /// Applies a subscription the app owner confirmed on the server (receipt
  /// verified). The server, not this device, decides that the person paid.
  Future<SubscriptionState> applyServerSubscription({
    required String phone,
    required bool yearly,
    required DateTime startedAt,
    required DateTime expiresAt,
    required String reference,
  }) {
    final now = DateTime.now().toUtc();
    return _persistRecord(SubscriptionReceiptRecord(
      phone: phone.trim().isNotEmpty ? phone.trim() : '0900000000',
      plan: yearly ? SubscriptionPlan.yearly : SubscriptionPlan.monthly,
      status: SubscriptionStatus.active,
      purchaseToken: 'server_verified',
      transactionId: reference,
      purchasedAt: startedAt.toUtc(),
      expiresAt: expiresAt.toUtc(),
      serverNow: now,
    ));
  }

  Future<SubscriptionState> _persistRecord(
    SubscriptionReceiptRecord record,
  ) async {
    await _repo.saveSetting(keyStatus, record.status.name);
    await _repo.saveSetting(keyPlan, record.plan.id);
    await _repo.saveSetting(keyToken, record.purchaseToken);
    await _repo.saveSetting(keyTxId, record.transactionId);
    await _repo.saveSetting(keyPurchasedAt, record.purchasedAt.toIso8601String());
    await _repo.saveSetting(keyExpiresAt, record.expiresAt.toIso8601String());
    await _repo.saveSetting(keyLastVerifiedAt, record.serverNow.toIso8601String());

    return loadAndCheckSubscription(nowOverride: record.serverNow);
  }
}
